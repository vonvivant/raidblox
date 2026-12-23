#!/usr/bin/env python3
"""Revisiones estáticas del repo. No necesitan `luau` ni Studio.

Cada regla nació de un bug que ya pasó, y que ninguna prueba de reglas puras
podía ver porque no es una cuestión de números sino de quién le avisa a quién.

1. Nadie mueve a un jugador sin avisarle al anti-cheat. Mover el personaje a
   mano (`raiz.CFrame = ...` o `PivotTo`) sin pedir gracia hace que el chequeo
   de velocidad lea el salto como imposible, **devuelva al jugador al punto de
   partida** y encima le anote una infracción. Así se reportaron las piedras
   teleport: "te hace viajar pero volvés a la piedra donde warpeaste". Lo mismo
   les pasaba a dos de los tres pergaminos, al empujón del recinto de un
   castillo y al "Ir" de depuración.

2. Todo código de error está clasificado: o tiene un texto para el jugador en
   `TEXTO_RECHAZO`, o figura en `CODIGOS_SILENCIOSOS` con su motivo. Solo 6 de
   las 40 pantallas miran el `ErrorCode`, así que un código sin clasificar es un
   rechazo que el jugador no ve: apretó un botón y no pasó nada.

3. Ningún remote tiene dos handlers. `OnInvoke` sobreescribe `OnServerInvoke`
   y el primer handler se pierde sin una palabra; `OnEvent` los acumula, con lo
   que un `UsarItem` se ejecutaría dos veces por disparo. El autodiagnóstico
   solo ve los remotes SIN handler, y el `assert` del puente solo salta si los
   dos registros llegan a correr: esta regla lo ve sin arrancar nada.

4. Ningún place se declara creado con `PlaceId = 0`. Cero significa "place no
   creado" y el portal se lo dice al jugador; una fila del registro que diga
   "creado" con cero es una afirmación falsa sobre el estado del proyecto. La
   regla también exige que toda zona y toda mazmorra de la config tenga su fila
   en el registro, para que no se agregue una zona y quede sin rastrear.

5. Toda etiqueta de CollectionService que algún sistema consume está en la
   tabla CONTRATOS del auditor del Workspace. El auditor es lo que le dice al
   diseñador qué poner y qué le falta a cada objeto; una etiqueta que el código
   usa y el auditor no conoce es un objeto que nadie va a saber cómo colocar.

6. Toda ruta `require(game.ServerScriptService...)` que aparece en la
   documentación corresponde a un archivo que existe. Es la ruta que una
   persona copia y pega en la barra de comandos de Studio: si el archivo se
   mueve y el documento no, la instrucción deja de funcionar y nadie se entera
   hasta que alguien la prueba.

7. Todo identificador que la documentación cita existe. Dos chequeos: que el
   token exista en algún lugar del código (o esté registrado en
   `tests/identificadores-documentados.txt` con su motivo), y que un valor
   dado como ejemplo de una tabla de configuración sea una clave de **esa**
   tabla. Nació del `ArbolRoble`: siete documentos, entre ellos dos tablas de
   contrato que le dicen a una persona qué atributo poner en Studio, citaban
   un nodo de recolección que nunca existió. Nadie lo vio hasta que la prueba
   T-011 lo cargó en el motor y el auditor lo marcó inválido. El segundo
   chequeo existe porque el primero no alcanza: un documento puede citar
   `Herrero` —que existe, pero es un arquetipo de NPC— como si fuera un nodo,
   y para el primer chequeo eso pasa limpio.

8. Todo servicio que declara `Cotiza = true` tiene una cotización registrada
   para su acción. Un servicio que promete cotizar y no tiene quién cotice
   deja `datos.Costos` sin su entrada, y el cliente no recibe el precio
   calculado. Pasó con los tres lotes del Cambista: la acción estaba
   registrada y funcionaba, la cotización no existía, y el único que lo
   notaba era el autodiagnóstico en una línea que había que ir a leer. Esta
   regla lo ve sin arrancar nada.

9. Todo almacén que se abre usa un nombre que depende de `IsStudio()`. Es la
   regla que convierte en permanente una auditoría que hice a mano: de los
   nueve almacenes del proyecto, ocho llevaban sufijo en Studio y el
   MemoryStore de mazmorras no, y lo único que lo protegía era una condición
   de flujo (`or RunService:IsStudio()`) que alguien iba a querer sacar justo
   para probar servidores reservados. Revisar treinta y ocho archivos a mano
   no es algo que vaya a pasar seguido; esto sí.

10. Toda habilidad disponible que nombra una mecánica especial
    (`Especial = "X"`) tiene esa mecánica registrada en el servidor. Una
    habilidad con un especial que nadie registró cobra maná y recarga y no hace
    nada: el motor saltea el especial que no encuentra. Las habilidades que
    figuran en una tabla `PENDIENTES` del mismo archivo están exentas, porque
    el servidor las rechaza antes de cobrar; sacar una de ahí obliga a que su
    mecánica exista. Es lo que el documento del Asesino llama "handler
    disponible".

11. Las tablas de estado de `docs/asesino.md` y `docs/arquero.md` no
    contradicen al servidor. Una habilidad que su config todavía rechaza no puede figurar como
    implementada, y una que el servidor ya deja usar no puede seguir como
    pendiente. Sin esto, el documento puede decir "listo" de algo que no anda,
    que es justo lo que el documento maestro prohíbe.

Corre con: python3 tests/estaticas.py
"""

import pathlib
import re
import sys

RAIZ = pathlib.Path(__file__).resolve().parent.parent
SERVIDOR = RAIZ / "src" / "ServerScriptService"
TYPES = RAIZ / "src" / "ReplicatedStorage" / "Shared" / "Types.luau"
PUENTE = RAIZ / "src" / "ReplicatedStorage" / "Modules" / "NetworkBridge.luau"

MOVIMIENTO = re.compile(r"(raiz\.CFrame\s*=|personaje:PivotTo|Modelo:PivotTo|\.Character[^\n]*PivotTo)")
# El anti-cheat es el que implementa la corrección: se exceptúa a sí mismo.
SIN_GRACIA_OK = {"AntiCheat.luau"}


def regla_movimientos() -> list[str]:
    fallas = []
    for archivo in sorted(SERVIDOR.rglob("*.luau")):
        if archivo.name in SIN_GRACIA_OK:
            continue
        texto = archivo.read_text(encoding="utf-8")
        if not MOVIMIENTO.search(texto):
            continue
        if "AntiCheat.Mover" in texto or "AntiCheat.Gracia" in texto:
            continue
        fallas.append(
            f"{archivo.relative_to(RAIZ)} mueve un personaje sin nombrar al anti-cheat"
            " (usá AntiCheat.Mover, que pide la gracia en el mismo paso)"
        )
    return fallas


def _claves(texto: str, tabla: str) -> set[str]:
    bloque = re.search(rf"local {tabla}[^=]*= \{{(.*?)\n\}}", texto, re.S)
    if not bloque:
        return set()
    return set(re.findall(r"^\t(\w+) =", bloque.group(1), re.M))


def regla_codigos_de_error() -> list[str]:
    tipos = TYPES.read_text(encoding="utf-8")
    bloque = re.search(r"export type CodigoError =(.*?)\n\n", tipos, re.S)
    if not bloque:
        return ["no encontré `export type CodigoError` en Types.luau"]
    codigos = set(re.findall(r'"(\w+)"', bloque.group(1)))

    puente = PUENTE.read_text(encoding="utf-8")
    con_texto = _claves(puente, "TEXTO_RECHAZO")
    silenciosos = _claves(puente, "CODIGOS_SILENCIOSOS")
    if not con_texto or not silenciosos:
        return ["no pude leer TEXTO_RECHAZO o CODIGOS_SILENCIOSOS en NetworkBridge.luau"]

    fallas = []
    for codigo in sorted(codigos - con_texto - silenciosos):
        fallas.append(
            f"el código de error {codigo} no está clasificado en NetworkBridge:"
            " ponele un texto en TEXTO_RECHAZO o declaralo en CODIGOS_SILENCIOSOS con su motivo"
        )
    for codigo in sorted((con_texto | silenciosos) - codigos):
        fallas.append(f"NetworkBridge clasifica {codigo}, que ya no existe en Types.CodigoError")
    for codigo in sorted(con_texto & silenciosos):
        fallas.append(f"el código {codigo} está en las dos listas: decidí si avisa o no")
    return fallas


REGISTRO = re.compile(r'Server\.On(?:Invoke|Event)\(\s*"(\w+)"')


def regla_un_handler_por_remote() -> list[str]:
    donde: dict[str, list[str]] = {}
    for archivo in sorted(SERVIDOR.rglob("*.luau")):
        texto = archivo.read_text(encoding="utf-8")
        for nombre in REGISTRO.findall(texto):
            donde.setdefault(nombre, []).append(str(archivo.relative_to(RAIZ)))
    fallas = []
    for nombre, archivos in sorted(donde.items()):
        if len(archivos) > 1:
            fallas.append(f"el remote {nombre} se registra {len(archivos)} veces: " + ", ".join(archivos))
    return fallas


REGISTRO_PLACES = RAIZ / "docs" / "registro-places.md"
CONFIGS = RAIZ / "src" / "ReplicatedStorage" / "Configs"


def regla_registro_de_places() -> list[str]:
    if not REGISTRO_PLACES.exists():
        return ["falta docs/registro-places.md"]
    texto = REGISTRO_PLACES.read_text(encoding="utf-8")
    bloque = re.search(r"<!-- REGISTRO:INICIO -->(.*?)<!-- REGISTRO:FIN -->", texto, re.S)
    if not bloque:
        return ["no encontré las marcas REGISTRO:INICIO / REGISTRO:FIN en docs/registro-places.md"]

    # Filas: | `idZona` | Nombre | PlaceId | Creado | Configurado | Sincronizado | Probado |
    filas = {}
    for linea in bloque.group(1).splitlines():
        campos = [c.strip() for c in linea.strip().strip("|").split("|")]
        if len(campos) != 7 or not campos[0].startswith("`"):
            continue
        filas[campos[0].strip("`")] = {"placeid": campos[2], "creado": campos[3].lower()}
    if not filas:
        return ["no pude leer ninguna fila del registro de places"]

    fallas = []
    for zona, datos in sorted(filas.items()):
        creado = datos["creado"] in ("sí", "si", "yes")
        pid = datos["placeid"]
        if creado and pid in ("—", "-", "", "0"):
            fallas.append(
                f"el registro dice que {zona} está creado pero su PlaceId es {pid!r}:"
                " PlaceId 0 (o vacío) significa place no creado"
            )
        if not creado and pid not in ("—", "-", ""):
            fallas.append(f"{zona} tiene PlaceId {pid} en el registro pero figura como no creado")

    # Toda zona y mazmorra de la config tiene que tener su fila. Se lee solo
    # dentro de la tabla que corresponde: `ZoneConfig` tiene varias tablas con
    # la misma forma (una de ellas es la del minimapa) y tomarlas todas metía
    # entradas que no son zonas.
    declaradas = set()
    for archivo, tabla in (("ZoneConfig.luau", "Zonas"), ("MazmorrasConfig.luau", "Mazmorras")):
        ruta = CONFIGS / archivo
        if not ruta.exists():
            continue
        lineas = ruta.read_text(encoding="utf-8").splitlines()
        dentro = False
        for linea in lineas:
            if not dentro:
                dentro = bool(re.match(rf"^\t{tabla} = \{{", linea))
                continue
            if re.match(r"^\t\}", linea):
                break
            clave = re.match(r"^\t\t(\w+) = \{", linea)
            if clave:
                declaradas.add(clave.group(1))
    for zona in sorted(declaradas - set(filas)):
        fallas.append(f"la zona o mazmorra {zona} no tiene fila en docs/registro-places.md")
    return fallas


AUDITOR = RAIZ / "src" / "ServerScriptService" / "Herramientas" / "AuditorWorkspace.luau"

# Sitios donde una etiqueta aparece como literal. Se buscan las llamadas reales a
# CollectionService y las constantes que después se le pasan; no se busca
# `Etiqueta = "..."` sin punto, porque en las configs eso también nombra textos
# de interfaz ("10 honor") y daría falsos positivos.
PATRONES_ETIQUETA = (
    re.compile(r'CollectionService:(?:GetTagged|HasTag|AddTag|RemoveTag|GetInstanceAddedSignal|GetInstanceRemovedSignal)\(\s*"(\w+)"'),
    re.compile(r'^\s*local TAG_\w+ = "(\w+)"', re.M),
    re.compile(r'\.Tag\w* = "(\w+)"'),
    # Campo de tabla sin punto, como `TagZonaPvP = "ZonaPvP"` dentro de GameConfig.
    # Era el punto ciego de la primera versión de esta regla.
    re.compile(r'^\s*Tag\w+ = "(\w+)"', re.M),
    re.compile(r'\.Etiqueta = "(\w+)"'),
    re.compile(r'\bTags = \{([^}]*)\}'),
)


def regla_etiquetas_en_el_auditor() -> list[str]:
    if not AUDITOR.exists():
        return ["falta src/ServerScriptService/Herramientas/AuditorWorkspace.luau"]
    texto_auditor = AUDITOR.read_text(encoding="utf-8")
    conocidas = set(re.findall(r'Etiqueta = "(\w+)"', texto_auditor))
    if not conocidas:
        return ["no pude leer la tabla CONTRATOS del auditor"]

    usadas: dict[str, str] = {}
    for archivo in sorted(RAIZ.joinpath("src").rglob("*.luau")):
        if "Packages" in archivo.parts or archivo == AUDITOR:
            continue
        texto = archivo.read_text(encoding="utf-8")
        rel = str(archivo.relative_to(RAIZ))
        for patron in PATRONES_ETIQUETA:
            for hallado in patron.findall(texto):
                for etiqueta in re.findall(r'"(\w+)"', hallado) or [hallado]:
                    usadas.setdefault(etiqueta, rel)

    fallas = []
    for etiqueta, donde in sorted(usadas.items()):
        if etiqueta not in conocidas:
            fallas.append(
                f'la etiqueta "{etiqueta}" se usa en {donde} y no está en la tabla'
                " CONTRATOS de AuditorWorkspace.luau"
            )
    return fallas


RUTA_REQUIRE = re.compile(r"require\(game\.ServerScriptService\.([\w.]+)\)")


def regla_rutas_documentadas() -> list[str]:
    fallas = []
    for doc in sorted(RAIZ.joinpath("docs").glob("*.md")):
        texto = doc.read_text(encoding="utf-8")
        for ruta in set(RUTA_REQUIRE.findall(texto)):
            esperado = RAIZ.joinpath("src", "ServerScriptService", *ruta.split("."))
            if not esperado.with_suffix(".luau").exists() and not esperado.is_dir():
                fallas.append(
                    f"{doc.name} dice require(game.ServerScriptService.{ruta}) y no existe"
                    f" src/ServerScriptService/{'/'.join(ruta.split('.'))}.luau"
                )
    return fallas


# ----------------------------------------------------------------------
# Regla 7: identificadores citados en la documentación
# ----------------------------------------------------------------------

CONFIGS = RAIZ / "src" / "ReplicatedStorage" / "Configs"
REGISTRO_IDS = RAIZ / "tests" / "identificadores-documentados.txt"
SECCIONES_IDS = ("planificados", "historicos", "contraejemplos", "prosa")

# PascalCase: arranca en mayúscula y tiene al menos una minúscula. Lo segundo
# descarta los nombres técnicos (`SPAWN`, `NODE_VETA_HIERRO_001`), que por
# convención van en mayúsculas y nunca son claves de configuración.
TOKEN_DOC = re.compile(r"`([A-Z][A-Za-z0-9]*)`")
ES_PASCAL = re.compile(r"^[A-Z][A-Za-z0-9]*[a-z][A-Za-z0-9]*$")
# "p. ej." es como los documentos introducen un valor de ejemplo. Es el único
# disparador del segundo chequeo: sin él habría que adivinar cuál de los
# tokens de la línea es el valor y cuáles son nombres de atributo.
MARCA_EJEMPLO = re.compile(r"p\.\s*ej\.|por ejemplo|\bej\.")
RUTA_CONFIG = re.compile(
    r"`?\b([A-Z][A-Za-z0-9]*Config)((?:\.[A-Z][A-Za-z0-9]*)+)`?"
)
# Después de la marca, los ejemplos vienen encadenados: `A`, `B` o `C`.
SIGUIENTE_EJEMPLO = re.compile(r"^[\s,;]*(?:o|y|ó)?\s*`([A-Za-z][A-Za-z0-9]*)`")


def _limpiar_luau(texto: str) -> str:
    """Saca comentarios y cadenas para que contar llaves sea confiable."""
    texto = re.sub(r"--\[\[.*?\]\]", " ", texto, flags=re.S)
    texto = re.sub(r"--[^\n]*", " ", texto)
    texto = re.sub(r'"(?:\\.|[^"\\])*"', '""', texto)
    texto = re.sub(r"'(?:\\.|[^'\\])*'", "''", texto)
    return texto


def _vaciar_cadenas(texto: str) -> str:
    texto = re.sub(r'"(?:\\.|[^"\\])*"', '""', texto)
    return re.sub(r"'(?:\\.|[^'\\])*'", "''", texto)


def _sin_comentarios(texto: str) -> str:
    """Saca solo los comentarios (las cadenas quedan): para frases literales."""
    salida: list[str] = []
    for linea in re.sub(r"--\[\[.*?\]\]", " ", texto, flags=re.S).splitlines():
        # Un "--" dentro de una cadena no es comentario: se corta solo fuera de cadenas.
        en, i, corte = None, 0, len(linea)
        while i < len(linea):
            ch = linea[i]
            if en:
                if ch == "\\":
                    i += 2
                    continue
                if ch == en:
                    en = None
            elif ch in "\"'":
                en = ch
            elif linea.startswith("--", i):
                corte = i
                break
            i += 1
        salida.append(linea[:corte])
    return "\n".join(salida)


def _cuerpo_de_tabla(texto: str, tabla: str) -> str | None:
    """El texto entre las llaves de `tabla = {`, a cualquier indentación."""
    # Acepta las dos formas que usan los configs: la clave dentro de una tabla
    # literal (`Zonas = {`) y la asignación por campo (`Config.Castillos = {`),
    # que usan diez de los treinta y ocho archivos. Sin el prefijo opcional,
    # esas diez tablas resolvían a None y el chequeo 7b las salteaba en
    # silencio: un agujero de cobertura que no avisaba.
    m = re.search(
        rf"(?m)^\s*(?:[A-Za-z_]\w*\.)*{re.escape(tabla)}\s*=\s*\{{", texto
    )
    if not m:
        return None
    i = texto.index("{", m.start())
    prof = 0
    for j in range(i, len(texto)):
        if texto[j] == "{":
            prof += 1
        elif texto[j] == "}":
            prof -= 1
            if prof == 0:
                return texto[i + 1 : j]
    return None


def claves_de_ruta(texto_config: str, segmentos: list[str]) -> set[str] | None:
    """Claves de primer nivel de `Config.A.B`. None si la ruta no existe."""
    cuerpo = _limpiar_luau(texto_config)
    for seg in segmentos:
        cuerpo = _cuerpo_de_tabla(cuerpo, seg)  # type: ignore[assignment]
        if cuerpo is None:
            return None
    claves, prof = set(), 0
    for m in re.finditer(r"\{|\}|([A-Za-z_]\w*)\s*=", cuerpo):
        if m.group(0) == "{":
            prof += 1
        elif m.group(0) == "}":
            prof -= 1
        elif m.group(1) and prof == 0:
            claves.add(m.group(1))
    return claves


def leer_registro_ids(texto: str) -> tuple[dict[str, str], list[str]]:
    """Parsea el registro de excepciones. Devuelve (token -> motivo, quejas)."""
    registro: dict[str, str] = {}
    quejas: list[str] = []
    seccion = None
    for n, linea in enumerate(texto.splitlines(), 1):
        linea = linea.strip()
        if not linea or linea.startswith("#"):
            continue
        if linea.startswith("[") and linea.endswith("]"):
            seccion = linea[1:-1]
            if seccion not in SECCIONES_IDS:
                quejas.append(f"identificadores-documentados.txt:{n} sección desconocida [{seccion}]")
            continue
        if "=" not in linea:
            quejas.append(f"identificadores-documentados.txt:{n} esperaba `Token = motivo`: {linea!r}")
            continue
        token, motivo = (p.strip() for p in linea.split("=", 1))
        if seccion is None:
            quejas.append(f"identificadores-documentados.txt:{n} `{token}` está fuera de toda sección")
        if not motivo:
            quejas.append(
                f"identificadores-documentados.txt:{n} `{token}` no tiene motivo."
                " Un token sin motivo es indistinguible de un error"
            )
        registro[token] = motivo
    return registro, quejas


def revisar_identificadores(
    docs: dict[str, str],
    simbolos: set[str],
    tablas: dict[str, set[str] | None],
    registro: dict[str, str],
) -> list[str]:
    """El núcleo de la regla 7, sin tocar el disco. Lo ejercita la autoprueba.

    `docs`: nombre -> texto. `simbolos`: todo lo que el código menciona.
    `tablas`: "ZoneConfig.Zonas" -> claves, o None si esa ruta no existe.
    `registro`: las excepciones con su motivo.
    """
    fallas: list[str] = []
    for nombre in sorted(docs):
        texto = docs[nombre]
        # 7a: el token existe en algún lugar del código, o está registrado.
        for m in TOKEN_DOC.finditer(texto):
            token = m.group(1)
            if not ES_PASCAL.match(token):
                continue
            if token in simbolos or token in registro:
                continue
            linea = texto.count("\n", 0, m.start()) + 1
            fallas.append(
                f"{nombre}:{linea} cita `{token}` y no existe en src/, tests/ ni tools/."
                " Si el documento está mal, corregilo; si el símbolo está planificado,"
                " registralo en tests/identificadores-documentados.txt con su motivo"
            )
        # 7b: un ejemplo de una tabla de config es una clave de esa tabla.
        for n, linea_texto in enumerate(texto.splitlines(), 1):
            rutas = [
                f"{m.group(1)}{m.group(2)}" for m in RUTA_CONFIG.finditer(linea_texto)
            ]
            if not rutas:
                continue
            # Una ruta que no resuelve a una tabla de claves se saltea sin
            # chistar: `GameConfig.Datos.VersionEsquema` es un número y
            # `NpcArquetiposConfig.Faccion` es un campo de cada arquetipo.
            # Quejarse de eso daría veinte falsos positivos y enseñaría a
            # ignorar la regla. El precio es que un documento que nombre una
            # tabla renombrada pasa limpio; lo paga el chequeo 7a.
            validas: set[str] = set()
            for ruta in rutas:
                validas |= tablas.get(ruta) or set()
            if not validas:
                continue
            for marca in MARCA_EJEMPLO.finditer(linea_texto):
                cursor = marca.end()
                while True:
                    sig = SIGUIENTE_EJEMPLO.match(linea_texto[cursor:])
                    if not sig:
                        break
                    valor = sig.group(1)
                    cursor += sig.end()
                    if not ES_PASCAL.match(valor) or valor in registro:
                        continue
                    if valor not in validas:
                        fallas.append(
                            f"{nombre}:{n} da `{valor}` como ejemplo de"
                            f" {' / '.join(rutas)} y no es una clave de esa tabla"
                        )
    return fallas


def regla_identificadores_documentados() -> list[str]:
    docs: dict[str, str] = {}
    for doc in sorted(RAIZ.glob("*.md")) + sorted((RAIZ / "docs").glob("*.md")):
        if doc.name == "estado-git.md":  # generado, no versionado
            continue
        docs[doc.relative_to(RAIZ).as_posix()] = doc.read_text(encoding="utf-8")

    simbolos: set[str] = set()
    for raiz in ("src", "tests", "tools"):
        for archivo in (RAIZ / raiz).rglob("*"):
            if not archivo.is_file() or "__pycache__" in archivo.parts:
                continue
            try:
                contenido = archivo.read_text(encoding="utf-8")
            except (UnicodeDecodeError, OSError):
                continue
            simbolos |= set(re.findall(r"[A-Za-z_][A-Za-z0-9_]*", contenido))

    tablas: dict[str, set[str] | None] = {}
    for texto in docs.values():
        for m in RUTA_CONFIG.finditer(texto):
            ruta = f"{m.group(1)}{m.group(2)}"
            if ruta in tablas:
                continue
            archivo = CONFIGS / f"{m.group(1)}.luau"
            if not archivo.exists():
                tablas[ruta] = None
                continue
            tablas[ruta] = claves_de_ruta(
                archivo.read_text(encoding="utf-8"), m.group(2).strip(".").split(".")
            )

    registro, fallas = leer_registro_ids(REGISTRO_IDS.read_text(encoding="utf-8"))
    return fallas + revisar_identificadores(docs, simbolos, tablas, registro)


# ----------------------------------------------------------------------
# Regla 8: todo servicio que cotiza tiene quién lo cotice
# ----------------------------------------------------------------------

ARQUETIPOS = CONFIGS / "NpcArquetiposConfig.luau"
COTIZA = re.compile(r"Cotiza\s*=\s*true")
REGISTRA_COTIZACION = re.compile(r'RegistrarCotizacion\(\s*"(\w+)"')


def _bloque_que_contiene(texto: str, pos: int) -> str:
    """El constructor de tabla `{...}` más cercano que envuelve a `pos`."""
    prof, ini = 0, None
    for i in range(pos, -1, -1):
        if texto[i] == "}":
            prof += 1
        elif texto[i] == "{":
            if prof == 0:
                ini = i
                break
            prof -= 1
    if ini is None:
        return ""
    prof = 0
    for j in range(ini, len(texto)):
        if texto[j] == "{":
            prof += 1
        elif texto[j] == "}":
            prof -= 1
            if prof == 0:
                return texto[ini : j + 1]
    return texto[ini:]


def servicios_que_cotizan(config: str) -> list[tuple[str, str]]:
    """(id, accion) de cada servicio con `Cotiza = true`.

    Busca el constructor de tabla que envuelve a cada `Cotiza = true` en vez de
    recorrer la lista de servicios, porque no todos están escritos como
    literales: los tres lotes del Cambista los arma una función, y una regla
    que solo mirara los literales los dejaría afuera sin avisar.
    """
    encontrados: list[tuple[str, str]] = []
    for m in COTIZA.finditer(config):
        bloque = _bloque_que_contiene(config, m.start())
        accion = re.search(r'Accion\s*=\s*"(\w+)"', bloque)
        ident = re.search(r'Id\s*=\s*"(\w+)"', bloque)
        encontrados.append(
            (ident.group(1) if ident else "(id armado en código)", accion.group(1) if accion else "")
        )
    return encontrados


def revisar_cotizaciones(config: str, registradas: set[str]) -> list[str]:
    fallas: list[str] = []
    for id_servicio, accion in servicios_que_cotizan(config):
        if not accion:
            fallas.append(
                f"el servicio {id_servicio} declara Cotiza = true y no dice qué acción usa"
            )
        elif accion not in registradas:
            fallas.append(
                f"el servicio {id_servicio} declara Cotiza = true con la acción {accion}"
                " y nadie registró una cotización para esa acción:"
                " el cliente no va a recibir el precio calculado"
            )
    return fallas


def regla_cotizaciones_completas() -> list[str]:
    registradas: set[str] = set()
    for archivo in sorted(SERVIDOR.rglob("*.luau")):
        registradas |= set(REGISTRA_COTIZACION.findall(archivo.read_text(encoding="utf-8")))
    return revisar_cotizaciones(ARQUETIPOS.read_text(encoding="utf-8"), registradas)


# ----------------------------------------------------------------------
# Regla 9: los almacenes saben distinguir Studio de producción
# ----------------------------------------------------------------------

# `ProfileStore.New` entra acá porque es la puerta del almacén más importante
# de todos, el perfil del jugador.
ABRE_ALMACEN = re.compile(
    r"(GetDataStore|GetOrderedDataStore|GetHashMap|GetSortedMap|ProfileStore\.New)\s*\("
)
# Código de terceros: no lo tocamos, y quien lo usa pasa el nombre ya resuelto.
ALMACENES_AJENOS = ("Packages/",)


def _argumentos(texto: str, desde: int) -> str:
    """El texto entre los paréntesis de una llamada que arranca en `desde`."""
    i = texto.index("(", desde)
    prof = 0
    for j in range(i, len(texto)):
        if texto[j] == "(":
            prof += 1
        elif texto[j] == ")":
            prof -= 1
            if prof == 0:
                return texto[i + 1 : j]
    return texto[i + 1 :]


def revisar_almacenes(archivos: dict[str, str]) -> list[str]:
    """Cada apertura de almacén usa un nombre que depende de IsStudio().

    Acepta las cuatro formas que usa el proyecto: el `if IsStudio()` escrito en
    la propia llamada, y el nombre armado en una constante local (`NOMBRE_STORE`,
    `NOMBRE_MEMORIA`, `SUFIJO`), que se resuelve leyendo su definición.
    """
    fallas: list[str] = []
    for nombre_archivo in sorted(archivos):
        if any(a in nombre_archivo for a in ALMACENES_AJENOS):
            continue
        texto = archivos[nombre_archivo]
        locales: dict[str, str] = dict(
            re.findall(r"(?m)^\s*local\s+(\w+)\s*=\s*(.+)$", texto)
        )
        for m in ABRE_ALMACEN.finditer(texto):
            args = _argumentos(texto, m.start())
            consciente = "IsStudio" in args
            if not consciente:
                for ident in re.findall(r"[A-Za-z_]\w*", args):
                    if "IsStudio" in locales.get(ident, ""):
                        consciente = True
                        break
            if not consciente:
                linea = texto.count("\n", 0, m.start()) + 1
                fallas.append(
                    f"{nombre_archivo}:{linea} abre un almacén con un nombre que no"
                    f" distingue Studio de producción: {args.strip()!r}."
                    " Una prueba con Play escribiría sobre los datos reales"
                )
    return fallas


def regla_almacenes_studio() -> list[str]:
    archivos: dict[str, str] = {}
    for archivo in sorted((RAIZ / "src").rglob("*.luau")):
        archivos[archivo.relative_to(RAIZ).as_posix()] = archivo.read_text(encoding="utf-8")
    return revisar_almacenes(archivos)


# ----------------------------------------------------------------------
# Regla 10: toda mecánica especial de una habilidad disponible existe
# ----------------------------------------------------------------------

REGISTRA_ESPECIAL = re.compile(r'(?:RegistrarEspecial|\bR)\(\s*"(\w+)"')
# "hito 3" (Asesino) o "hito B" (Arquero, hitos con letra).
PENDIENTE_EN_TABLA = re.compile(r'(?m)^\s*(\w+)\s*=\s*"hito \w+"')


def pendientes_de(texto: str) -> set[str]:
    """Las claves de la tabla `PENDIENTES` de un config, si tiene una.

    Busca el `= {` después del nombre y balancea llaves desde ahí: la línea
    tiene una anotación de tipo (`{ [string]: string }`) cuya `}` aparece antes
    que la de la tabla. La primera versión de esta función cortaba ahí y
    devolvía la tabla vacía, con lo que daba por disponibles a las 29
    pendientes. Lo encontró la propia regla 11 al correr por primera vez.
    """
    inicio = texto.find("local PENDIENTES")
    if inicio < 0:
        return set()
    abre = texto.find("= {", inicio)
    if abre < 0:
        return set()
    i = abre + 2
    prof = 0
    for j in range(i, len(texto)):
        if texto[j] == "{":
            prof += 1
        elif texto[j] == "}":
            prof -= 1
            if prof == 0:
                return set(PENDIENTE_EN_TABLA.findall(texto[i : j + 1]))
    return set()


def especiales_de(texto: str) -> list[tuple[str, str]]:
    """(id, especial) de cada habilidad que nombra una mecánica especial."""
    pares: list[tuple[str, str]] = []
    for m in re.finditer(r'Especial\s*=\s*"(\w+)"', texto):
        bloque = _bloque_que_contiene(texto, m.start())
        ident = re.search(r'\bId\s*=\s*"(\w+)"', bloque)
        if ident:
            pares.append((ident.group(1), m.group(1)))
    return pares


def revisar_especiales(configs: dict[str, str], registrados: set[str]) -> list[str]:
    fallas: list[str] = []
    for nombre in sorted(configs):
        texto = configs[nombre]
        exentas = pendientes_de(texto)
        for ident, especial in especiales_de(texto):
            if ident in exentas or especial in registrados:
                continue
            fallas.append(
                f"{nombre}: la habilidad {ident} usa la mecánica especial {especial!r} y"
                " nadie la registra con CombatManager.RegistrarEspecial. Cobraría maná y"
                " recarga sin hacer nada"
            )
    return fallas


def regla_especiales_registrados() -> list[str]:
    configs = {
        f.name: f.read_text(encoding="utf-8") for f in sorted(CONFIGS.glob("*.luau"))
    }
    registrados: set[str] = set()
    for archivo in sorted(SERVIDOR.rglob("*.luau")):
        registrados |= set(REGISTRA_ESPECIAL.findall(archivo.read_text(encoding="utf-8")))
    return revisar_especiales(configs, registrados)


# ----------------------------------------------------------------------
# Regla 11: el estado documentado del Asesino y del Arquero coincide con el servidor
# ----------------------------------------------------------------------

DOC_ASESINO = RAIZ / "docs" / "asesino.md"
ASESINO = CONFIGS / "AsesinoConfig.luau"
ESTADOS_PENDIENTES = {"Pendiente", "En desarrollo", "Bloqueado"}
ESTADOS_DISPONIBLES = {"Implementado sin verificar", "Probado", "Integrado y validado"}
FILA_ESTADO = re.compile(r"^\|\s*\d+\s*\|\s*`(\w+)`\s*\|\s*([^|]+?)\s*\|")


ID_CATALOGO = re.compile(r'Numero = \d+,\s*(?:Ref = "\w+",\s*)?Id = "(\w+)"')


def revisar_estado_clase(
    config: str, doc: str, clase: str, marca: str, archivo: str, ids: list[str] | None = None
) -> list[str]:
    """La tabla de estado de docs/<clase>.md contra los `PENDIENTES` del config.

    Sirve para todas las clases de 30 habilidades (Asesino, Arquero): cada
    una tiene su doc, su marca y su config. `ids`: para un config que arma su
    catálogo con funciones (el Bardo) y no con `Numero = …, Id = …`.
    """
    if ids is None:
        ids = ID_CATALOGO.findall(config)
    pendientes = pendientes_de(config)
    inicio, fin = f"<!-- {marca}:inicio -->", f"<!-- {marca}:fin -->"
    if inicio not in doc:
        return [f"{archivo} no tiene la tabla de estado entre sus marcas"]
    tramo = doc.split(inicio, 1)[1].split(fin, 1)[0]
    documentado: dict[str, str] = {}
    for linea in tramo.splitlines():
        m = FILA_ESTADO.match(linea.strip())
        if m:
            documentado[m.group(1)] = m.group(2)
    fallas: list[str] = []
    for ident in ids:
        estado = documentado.get(ident)
        if estado is None:
            fallas.append(f"{archivo} no dice en qué estado está {ident}")
        elif ident in pendientes and estado not in ESTADOS_PENDIENTES:
            fallas.append(
                f"{archivo} dice que {ident} está {estado!r}, pero el servidor"
                f" todavía la rechaza (está en {clase}Config.Pendientes)"
            )
        elif ident not in pendientes and estado not in ESTADOS_DISPONIBLES:
            fallas.append(
                f"{archivo} dice que {ident} está {estado!r}, pero el servidor ya"
                " la deja usar: actualizá el estado"
            )
    for ident in documentado:
        if ident not in ids:
            fallas.append(f"{archivo} da estado a {ident}, que no está en el catálogo")
    return fallas


def revisar_estado_asesino(config: str, doc: str) -> list[str]:
    return revisar_estado_clase(config, doc, "Asesino", "estado-asesino", "docs/asesino.md")


def revisar_estado_arquero(config: str, doc: str) -> list[str]:
    return revisar_estado_clase(config, doc, "Arquero", "estado-arquero", "docs/arquero.md")


def revisar_estado_summoner(config: str, doc: str) -> list[str]:
    return revisar_estado_clase(config, doc, "Summoner", "estado-summoner", "docs/summoner.md")


def regla_estado_asesino() -> list[str]:
    return revisar_estado_asesino(
        ASESINO.read_text(encoding="utf-8"), DOC_ASESINO.read_text(encoding="utf-8")
    )


DOC_ARQUERO = RAIZ / "docs" / "arquero.md"
ARQUERO = CONFIGS / "ArqueroConfig.luau"


def regla_estado_arquero() -> list[str]:
    return revisar_estado_arquero(
        ARQUERO.read_text(encoding="utf-8"), DOC_ARQUERO.read_text(encoding="utf-8")
    )


DOC_SUMMONER = RAIZ / "docs" / "summoner.md"
SUMMONER = CONFIGS / "SummonerConfig.luau"


def regla_estado_summoner() -> list[str]:
    return revisar_estado_summoner(
        SUMMONER.read_text(encoding="utf-8"), DOC_SUMMONER.read_text(encoding="utf-8")
    )


DOC_BARDO = RAIZ / "docs" / "bardo-bufon.md"
BARDO = CONFIGS / "BardoBufonConfig.luau"
# El catálogo del Bardo se arma con `buff(1, "Id", …)`, `debuff(…)` y `danio(…)`.
ID_CATALOGO_BARDO = re.compile(r'\b(?:buff|debuff|danio)\(\s*\d+,\s*"(\w+)"')


def revisar_estado_bardo(config: str, doc: str) -> list[str]:
    ids = ID_CATALOGO_BARDO.findall(config)
    if len(ids) != 30:
        return [f"BardoBufonConfig: se esperaban 30 habilidades en el catálogo y se leyeron {len(ids)}"]
    return revisar_estado_clase(config, doc, "BardoBufon", "estado-bardo", "docs/bardo-bufon.md", ids)


def regla_estado_bardo() -> list[str]:
    return revisar_estado_bardo(BARDO.read_text(encoding="utf-8"), DOC_BARDO.read_text(encoding="utf-8"))


# Regla 18 (hito L): sin posturas del Bardo. Ningún archivo de src usa
# SONG/DANCE, la API de posturas ni el atributo PosturaBardo (fuera de
# comentarios); la acción obsoleta solo puede aparecer en BardoBufonManager,
# que la descarta sin efectos.
POSTURA_PROHIBIDA = re.compile(r"\b(SONG|DANCE|PosturaDe|PosturaInicial|EsperaPostura|BardoPostura|PosturaBardo)\b")
POSTURA_SOLO_MANAGER = re.compile(r"\b(CambiarPostura)\b")


def revisar_sin_posturas(archivos: dict[str, str]) -> list[str]:
    fallas: list[str] = []
    for ruta, texto in archivos.items():
        for n, linea in enumerate(texto.splitlines(), 1):
            codigo = linea.split("--", 1)[0]
            if POSTURA_PROHIBIDA.search(codigo):
                fallas.append(f"{ruta}:{n}: postura del Bardo (eliminadas en el hito L): {linea.strip()}")
            elif POSTURA_SOLO_MANAGER.search(codigo) and not ruta.endswith("BardoBufonManager.luau"):
                fallas.append(f"{ruta}:{n}: {POSTURA_SOLO_MANAGER.search(codigo).group(1)} fuera de BardoBufonManager: {linea.strip()}")
    return fallas


def regla_sin_posturas() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    return revisar_sin_posturas(archivos)


# Regla 19 (13/12): el Bardo canta y baila sin restricciones de composición
# de la Party. En el código del Bardo (config, manager, reglas, UI) no puede
# volver una afinidad por clase o arma para RECIBIR buffs, ni mirar la raza,
# ni exigir compañeros (mensajes de «necesitás un mago», «requiere party»...).
COMPOSICION_PROHIBIDA = re.compile(r"\b(AfinidadClase|AfinidadArma|AfinidadDe|afinidadDe|HYBRID|Raza)\b")
MENSAJE_COMPOSICION = re.compile(
    r"(afinidad (m[aá]gica|f[ií]sica)|necesit[aá]s un (mago|guerrero|tanque|arquero)|requiere (una )?party|integrantes suficientes|composici[oó]n del grupo)",
    re.I,
)
ARCHIVOS_BARDO = ("BardoBufonConfig.luau", "BardoBufonManager.luau", "ReglasBardo.luau", "EstadosBardo.luau", "BardoBufonUI.client.luau")


def revisar_composicion_bardo(archivos: dict[str, str]) -> list[str]:
    fallas: list[str] = []
    for ruta, texto in archivos.items():
        if not ruta.endswith(ARCHIVOS_BARDO):
            continue
        for n, linea in enumerate(texto.splitlines(), 1):
            codigo = linea.split("--", 1)[0]
            m = COMPOSICION_PROHIBIDA.search(codigo) or MENSAJE_COMPOSICION.search(codigo)
            if m:
                fallas.append(f"{ruta}:{n}: restricción de composición de la Party ({m.group(0)}): {linea.strip()}")
    return fallas


def regla_composicion_bardo() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    return revisar_composicion_bardo(archivos)


# ----------------------------------------------------------------------
# Regla 20: Mago Elemental: el elemento lo decide el perfil y lo cambia solo
# un altar; cada mecánica declarada tiene su manejador en el servidor
# ----------------------------------------------------------------------
#
# Lo que tiene que seguir siendo cierto en el texto:
#   * Ninguna habilidad del catálogo declara un manejador (Handler = "ME_x")
#     que el servidor no registre (RegistrarEspecial("ME_x")): un Especial sin
#     registrar no haría nada (no cuenta como implementada).
#   * Solo TemplosElementales escribe el atributo visual `ElementoActivo`, y
#     ningún script del servidor lo LEE para decidir algo (decide el perfil).
#   * El campo del perfil `MagoElemental` solo se escribe en DataManager.
#   * No hay un remote para elegir o cambiar el elemento.

MANEJADOR_DECLARADO = re.compile(r'Handler\s*=\s*"(ME_[A-Za-z]+)"')
MANEJADOR_REGISTRADO = re.compile(r'RegistrarEspecial\(\s*"(ME_[A-Za-z]+)"')
REMOTE_ELEMENTO = re.compile(r"^\s*(\w*(?:Elegir|Cambiar|Set|Poner)Elemento\w*)\s*=\s*\{", re.M)


def revisar_mago_elemental(archivos: dict[str, str]) -> list[str]:
    fallas: list[str] = []
    config = next((t for r, t in archivos.items() if r.endswith("MagoElementalConfig.luau")), "")
    manager = next((t for r, t in archivos.items() if r.endswith("MagoElementalManager.luau")), "")
    declarados = set(MANEJADOR_DECLARADO.findall(config))
    registrados = set(MANEJADOR_REGISTRADO.findall(manager))
    for falta in sorted(declarados - registrados):
        fallas.append(f"MagoElementalConfig: el manejador {falta} no está registrado en MagoElementalManager")
    for ruta, texto in archivos.items():
        servidor = "ServerScriptService" in ruta
        for n, linea in enumerate(texto.splitlines(), 1):
            codigo = re.sub(r'"[^"]*"', lambda m: m.group(0) if "ElementoActivo" in m.group(0) else '""', linea.split("--", 1)[0])
            if 'SetAttribute("ElementoActivo"' in codigo and not ruta.endswith("TemplosElementales.luau"):
                fallas.append(f"{ruta}:{n}: solo TemplosElementales publica ElementoActivo")
            if servidor and 'GetAttribute("ElementoActivo"' in codigo:
                fallas.append(f"{ruta}:{n}: el servidor no decide con el atributo ElementoActivo (usa el perfil)")
            if re.search(r"\b(?:datos|d|Data|data|perfil)\.MagoElemental\s*=[^=]", codigo) and not ruta.endswith("DataManager.luau"):
                fallas.append(f"{ruta}:{n}: el campo MagoElemental del perfil solo lo escribe DataManager.Consagrar")
        if ruta.endswith("NetworkBridge.luau"):
            for m in REMOTE_ELEMENTO.finditer(texto):
                fallas.append(f"{ruta}: remote {m.group(1)}: el elemento no se elige por red")
    return fallas


def regla_mago_elemental() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    return revisar_mago_elemental(archivos)


# ----------------------------------------------------------------------
# Regla 21: Paladín
# ----------------------------------------------------------------------
#
#   * Todo manejador PA_x del catálogo está registrado en PaladinManager.
#   * PaladinConfig no declara ningún efecto de daño (la clase no ataca).
#   * Solo PaladinManager publica el atributo `FeCargas`, y ningún script del
#     servidor lo lee para decidir (la Fe vive en la memoria del servidor).
#   * No hay remote que fije o pida Fe.

MANEJADOR_PA_DECLARADO = re.compile(r'Handler\s*=\s*"(PA_[A-Za-z]+)"')
MANEJADOR_PA_REGISTRADO = re.compile(r'\bR\(\s*"(PA_[A-Za-z]+)"')
REMOTE_FE = re.compile(r"^\s*(\w*(?:Fe|Fe[A-Z]\w*|Faith\w*))\s*=\s*\{", re.M)


def revisar_paladin(archivos: dict[str, str]) -> list[str]:
    fallas: list[str] = []
    config = next((t for r, t in archivos.items() if r.endswith("Configs/PaladinConfig.luau")), "")
    manager = next((t for r, t in archivos.items() if r.endswith("PaladinManager.luau")), "")
    if not config or not manager:
        return ["Paladín: falta PaladinConfig o PaladinManager"]
    for falta in sorted(set(MANEJADOR_PA_DECLARADO.findall(config)) - set(MANEJADOR_PA_REGISTRADO.findall(manager))):
        fallas.append(f"PaladinConfig: el manejador {falta} no está registrado en PaladinManager")
    for n, linea in enumerate(config.splitlines(), 1):
        codigo = linea.split("--", 1)[0]
        if re.search(r'Tipo\s*=\s*"Danio(?:Tiempo)?"', codigo):
            fallas.append(f"PaladinConfig:{n}: el Paladín no hace daño")
    for ruta, texto in archivos.items():
        servidor = "ServerScriptService" in ruta
        for n, linea in enumerate(texto.splitlines(), 1):
            codigo = linea.split("--", 1)[0]
            if 'SetAttribute("FeCargas"' in codigo and not ruta.endswith("PaladinManager.luau"):
                fallas.append(f"{ruta}:{n}: solo PaladinManager publica FeCargas")
            if servidor and 'GetAttribute("FeCargas"' in codigo:
                fallas.append(f"{ruta}:{n}: el servidor no decide con el atributo FeCargas")
        if ruta.endswith("NetworkBridge.luau"):
            for m in REMOTE_FE.finditer(texto):
                fallas.append(f"{ruta}: remote {m.group(1)}: la Fe no viaja del cliente al servidor")
    return fallas


def revisar_matriz_paladin(config: str, banco: str) -> list[str]:
    """Cada SkillId del catálogo tiene su caso en el banco del servidor
    (tests/paladin-servidor.spec.luau): la matriz de QA no puede perder una fila."""
    fallas: list[str] = []
    ids = sorted(set(re.findall(r'Id = "(PALADIN_\d{3})"', config)))
    if len(ids) != 30:
        fallas.append(f"Paladín: el catálogo tiene {len(ids)} habilidades (contrato: 30)")
    casos = re.findall(r'caso\("(\d{3}) ', banco)
    for sid in ids:
        if sid[-3:] not in casos:
            fallas.append(f"tests/paladin-servidor.spec.luau: {sid} sin caso propio en el banco del servidor")
    return fallas


def regla_paladin() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    config = next((t for r, t in archivos.items() if r.endswith("Configs/PaladinConfig.luau")), "")
    banco_ruta = RAIZ / "tests" / "paladin-servidor.spec.luau"
    banco = banco_ruta.read_text(encoding="utf-8") if banco_ruta.exists() else ""
    return revisar_paladin(archivos) + revisar_matriz_paladin(config, banco)


# ----------------------------------------------------------------------
# Regla 22: una sola autoridad para cargar personajes
# ----------------------------------------------------------------------
#
#   * LoadCharacterAsync / LoadCharacter solo en Resurrecciones.luau (el
#     coordinador). Cualquier otro sistema pide Resurrecciones.Forzar.
#   * Main apaga Players.CharacterAutoLoads antes de requerir ningún sistema,
#     y nadie lo vuelve a prender.
#   * Los remotes de muerte (Reaparecer, EspectarLista) no reciben argumentos
#     del cliente: el servidor decide la muerte, la hora y el lugar.

CARGA_PERSONAJE = re.compile(r"\bLoadCharacter(?:Async)?\s*[(,]|\.LoadCharacter(?:Async)?\b")
AUTOLOADS = re.compile(r"CharacterAutoLoads\s*=\s*(true|false)")


def revisar_reaparicion(archivos: dict[str, str]) -> list[str]:
    fallas: list[str] = []
    for ruta, texto in archivos.items():
        for n, linea in enumerate(texto.splitlines(), 1):
            codigo = linea.split("--", 1)[0]
            if CARGA_PERSONAJE.search(codigo) and not ruta.endswith("Combate/Resurrecciones.luau"):
                fallas.append(f"{ruta}:{n}: solo Resurrecciones carga personajes (pedí Resurrecciones.Forzar)")
            m = AUTOLOADS.search(codigo)
            if m and m.group(1) == "true" and not ruta.endswith("Combate/Resurrecciones.luau"):
                fallas.append(f"{ruta}:{n}: CharacterAutoLoads tiene que quedar apagado (salvo la emergencia del coordinador)")
    main = next((t for r, t in archivos.items() if r.endswith("Main.server.luau")), "")
    apagado = main.find("Players.CharacterAutoLoads = false")
    primer_sistema = main.find("require(Systems")
    if apagado < 0:
        fallas.append("Main.server.luau: falta Players.CharacterAutoLoads = false")
    elif primer_sistema >= 0 and apagado > primer_sistema:
        fallas.append("Main.server.luau: CharacterAutoLoads se apaga después de requerir sistemas")
    for ruta, texto in archivos.items():
        if ruta.endswith(("Combate/Resurrecciones.luau", "Modules/ReglasVida.luau", "Modules/CoordinadorVida.luau")):
            for n, linea in enumerate(texto.splitlines(), 1):
                if "Cooldown" in linea.split("--", 1)[0]:
                    fallas.append(f"{ruta}:{n}: morir, revivir o reaparecer no toca recargas")
    if main and "Resurrecciones.Emergencia()" not in main:
        fallas.append("Main.server.luau: sin coordinador nadie tendría personaje (falta Resurrecciones.Emergencia)")
    res = next((t for r, t in archivos.items() if r.endswith("Combate/Resurrecciones.luau")), "")
    for remote in ("Reaparecer", "EspectarLista"):
        if f'OnInvoke("{remote}", function(player: Player): any' not in res:
            fallas.append(f"Resurrecciones: el remote {remote} no puede tomar argumentos del cliente")
    # El estado de muerte es privado del dueño: nunca en atributos públicos.
    for ruta, texto in archivos.items():
        for n, linea in enumerate(texto.splitlines(), 1):
            if ESTADO_PUBLICO.search(linea.split("--", 1)[0]):
                fallas.append(f"{ruta}:{n}: el estado de muerte va por EstadoVida (solo al dueño), no en atributos")
    # Single-flight físico: la marca de LoadCharacterAsync la suelta solo su
    # dueña y nunca el tiempo.
    coord = next((t for r, t in archivos.items() if r.endswith("Modules/CoordinadorVida.luau")), "")
    if coord:
        # Solo dos lugares sueltan la marca: la invocación dueña al volver
        # (soltarFisica) y la salida del jugador (Olvidar). Nunca el tiempo.
        sueltas = [l for l in coord.splitlines() if "Fisicas[jugador] = nil" in l.split("--", 1)[0]]
        cuerpo_soltar = cuerpo_funcion(coord, "soltarFisica") or ""
        cuerpo_olvidar = cuerpo_funcion(coord, "CoordinadorVida.Olvidar") or ""
        if (
            len(sueltas) != 2
            or "if self.Fisicas[jugador] == inv then\n\t\tself.Fisicas[jugador] = nil" not in cuerpo_soltar
            or "self.Fisicas[jugador] = nil" not in cuerpo_olvidar
        ):
            fallas.append("CoordinadorVida: la marca física solo la suelta la invocación dueña al volver (o la salida del jugador)")
        if re.search(r"TimeoutCarga\s*\*", coord):
            fallas.append("CoordinadorVida: el tiempo no autoriza otra LoadCharacterAsync (nada de techos por tiempo)")
    for archivo, funcion, tokens, prohibidos, porque in CONTRATOS_VIDA:
        texto = next((t for r, t in archivos.items() if r.endswith(archivo)), None)
        if texto is None:
            continue
        cuerpo = cuerpo_funcion(texto, funcion)
        if cuerpo is None:
            fallas.append(f"{archivo}: falta {funcion} ({porque})")
            continue
        pos = 0
        for tok in tokens:
            i = cuerpo.find(tok, pos)
            if i < 0:
                fallas.append(f"{archivo}:{funcion}: falta o está fuera de orden «{tok}» ({porque})")
                break
            pos = i + len(tok)
        codigo = "\n".join(l.split("--", 1)[0] for l in cuerpo.splitlines())
        for tok in prohibidos:
            if tok in codigo:
                fallas.append(f"{archivo}:{funcion}: no puede tener «{tok}» ({porque})")
    # Simulador de cargas: aislado de producción. Solo lo tocan Resurrecciones
    # (envoltura, con RunService:IsStudio()) y DebugStudio (barra de comandos
    # de Studio); ningún script de cliente ni remote.
    for ruta, texto in archivos.items():
        if "SimuladorCargas" not in texto or ruta.endswith(("Pruebas/SimuladorCargas.luau", "Combate/Resurrecciones.luau", "Systems/DebugStudio.luau")):
            continue
        fallas.append(f"{ruta}: el simulador de cargas solo se usa desde Resurrecciones y DebugStudio (herramienta de Studio)")
    sim = next((t for r, t in archivos.items() if r.endswith("Pruebas/SimuladorCargas.luau")), None)
    if sim is None:
        fallas.append("falta Systems/Pruebas/SimuladorCargas.luau (herramienta de cargas lentas)")
    else:
        codigo_sim = "\n".join(l.split("--", 1)[0] for l in sim.splitlines())
        for prohibido in ("RemoteEvent", "RemoteFunction", "NetworkBridge", "OnServerEvent", "OnServerInvoke", "LoadCharacter", "game:GetService"):
            if prohibido in codigo_sim:
                fallas.append(f"SimuladorCargas: no puede usar «{prohibido}» (lógica pura, sin remotes ni cargas propias)")
    if "EsStudio = function(): boolean\n\t\treturn RunService:IsStudio()" not in res:
        fallas.append("Resurrecciones: el simulador de cargas tiene que mirar RunService:IsStudio()")
    # Desfibrilador del Chatarrero: cada camino de fallo devuelve la recarga
    # (20 min) exactamente una vez; nunca dos devoluciones por intento.
    chat = next((t for r, t in archivos.items() if r.endswith("Combate/ChatarreroManager.luau")), "")
    i, j = chat.find('R("Revivir", {'), chat.find('R("Reingenieria"')
    if chat and (i < 0 or j < i):
        fallas.append("ChatarreroManager: falta el manejador Revivir")
    elif chat:
        bloque = "\n".join(l.split("--", 1)[0] for l in chat[i:j].splitlines())
        pos = 0
        for tok in ["local caida = caidoCerca(c)", "if not caida then", "CombatManager.Reembolsar(c, hab)",
                    "local token = Resurrecciones.Reservar(caida, c, 2)", "if not token then", "CombatManager.Reembolsar(c, hab)",
                    "AlTerminar = function(ok: boolean)", "if not ok then", "CombatManager.Reembolsar(c, hab)",
                    "if not arranco then", "Resurrecciones.Liberar(caida, token)", "CombatManager.Reembolsar(c, hab)"]:
            k = bloque.find(tok, pos)
            if k < 0:
                fallas.append(f"ChatarreroManager Revivir: falta o está fuera de orden «{tok}» (la recarga larga se devuelve en cada fallo)")
                break
            pos = k + len(tok)
        if bloque.count("Reembolsar(") != 4:
            fallas.append("ChatarreroManager Revivir: una devolución por camino de fallo (ni más ni menos)")
    # Crear una reserva solo con la ventana abierta: nadie llama a la regla de
    # la caída por fuera de ReglasVida.Reservar.
    for ruta, texto in archivos.items():
        if ruta.endswith(("Modules/ReglasVida.luau", "Modules/ReglasResurreccion.luau")):
            continue
        for n, linea in enumerate(texto.splitlines(), 1):
            if "ReglasResurreccion.Reservar(" in linea.split("--", 1)[0]:
                fallas.append(f"{ruta}:{n}: las reservas se crean con ReglasVida.Reservar (exige la ventana abierta)")
    for archivo, presentes, porque in PRESENCIAS_VIDA:
        texto = next((t for r, t in archivos.items() if r.endswith(archivo)), None)
        if texto is None:
            continue
        codigo = "\n".join(l.split("--", 1)[0] for l in texto.splitlines())
        for tok, veces in presentes:
            if codigo.count(tok) < veces:
                fallas.append(f"{archivo}: falta «{tok}» ({porque})")
    return fallas


ESTADO_PUBLICO = re.compile(r'SetAttribute\(\s*"(VidaEstado|MuerteVence|MuerteVoluntaria|MuerteRevivible|Rescate)"')

# Contratos de la orden del 15/12 (§13) sobre cualquier archivo de src.
CONTRATOS_VIDA: list[tuple[str, str, list[str], list[str], str]] = [
    ("Modules/CoordinadorVida.luau", "CoordinadorVida.Cargar",
     ["if self:FisicaPendiente(jugador) or self.Reconciliando[jugador] then", "return false, \"Ocupado\"", "ReglasVida.TomarCarga("],
     ["TimeoutCarga *", "f.Inicio <", "Inicio + "],
     "nunca dos LoadCharacterAsync pendientes por jugador, sin excepciones por tiempo"),
    ("Modules/CoordinadorVida.luau", "soltarFisica",
     ["if not inv.Pendiente then", "inv.Pendiente = false", "if self.Fisicas[jugador] == inv then"],
     [],
     "la invocación física la suelta solo su dueña, una vez, al volver"),
    ("Modules/CoordinadorVida.luau", "correr",
     ["self.Fisicas[jugador] = inv", "self.Deps.CargarPersonaje(jugador)", "soltarFisica(self, jugador, inv, ok, personaje)", "if not ReglasVida.Vigente(v, op) then", "reconciliar(", "ReglasVida.Validar(v, op, ch)", "ReglasVida.Confirmar(v, op)"],
     [],
     "un resultado obsoleto no confirma: se reconcilia el personaje que haya creado Roblox"),
    ("Modules/CoordinadorVida.luau", "vencer",
     ["ReglasVida.Fallar(v, carga, t, self.Cfg)", "fin(false, \"Tiempo\")"],
     ["Fisicas[jugador] = nil", "Pendiente = false"],
     "el vencimiento lógico avisa una vez y no suelta la física"),
    ("Modules/CoordinadorVida.luau", "CoordinadorVida.Pulso",
     ["local incidente = actualizarIncidente(self, colgadas, t)", "vencer(self, jugador, v, carga, t)", "if f and f.Pendiente then", "local protegida = incidente ~= nil", "(incidente.CalmaDesde == nil or incidente.Afectadas[f.Id] == true)", "if colgada and incidente and protegida then", "if not incidente.Afectadas[f.Id] then", "incidente.Afectadas[f.Id] = true", "m.ExpulsionesEvitadas += 1", "elseif colgada and not f.Avisada then", "f.Avisada = true", "return", "if self.Reconciliando[jugador] then"],
     ["Fisicas[jugador] = nil", "Pendiente = false"],
     "con una física pendiente o reconciliando no arranca nada; sin expulsiones en masa; cada invocación cuenta una vez por episodio"),
    ("Modules/CoordinadorVida.luau", "actualizarIncidente",
     ["if colgadas > self.Cfg.MaxColgadasParaExpulsar then", "if not inc then", "m.IncidentesIniciados += 1", "\"IncidentePlataformaIniciado\"", "if inc.CalmaDesde ~= nil then", "inc.CalmaDesde = nil", "inc.Reactivaciones += 1", "elseif inc then", "inc.CalmaDesde = t", "if calma == nil or t - calma < self.Cfg.EstabilidadIncidente then", "t - inc.UltimoDiagnostico >= self.Cfg.DiagnosticoIncidente", "inc.UltimoDiagnostico = t", "return inc", "self.Incidente = nil", "m.IncidentesResueltos += 1", "\"IncidentePlataformaResuelto\""],
     ["Jugador =", "jugador"],
     "un incidente de plataforma se registra una vez al empezar y una al terminar (tras EstabilidadIncidente s seguidos de calma; si vuelve, el mismo episodio), sin referencias a jugadores"),
    ("Modules/ReglasVida.luau", "ReglasVida.LimiteReserva",
     ["if c.ReservadaEn >= v.Vence then", "math.min(c.ReservaHasta, v.Vence)", "math.min(c.ReservaHasta, v.Vence + math.max(0, cfg.EsperaReservaMax))"],
     [],
     "una reserva termina como mucho en min(ReservaHasta, Vence + EsperaReservaMax) y solo si se tomó con la ventana abierta"),
    ("Modules/ReglasVida.luau", "ReglasVida.Reservar",
     ["if not ReglasVida.PuedeReservar(v, caida, ahora) then", "return false", "ReglasResurreccion.Reservar("],
     [],
     "no se crean reservas después del vencimiento"),
    ("Modules/ReglasVida.luau", "ReglasVida.Resucitable",
     ["ahora < v.Vence"],
     ["EsperaReservaMax", "ReservaHasta"],
     "crear una reserva no se amplía con la espera: esa es solo para completar"),
    ("MazmorraManager.luau", "derrota",
     ["terminar(inst, \"Derrota\", CFG.SegundosParaSalirTrasPerder)", "Resurrecciones.DerrotaDeInstancia(jugadoresDe(inst), claveMecanismos(inst))"],
     ["Resurrecciones.Acortar("],
     "una derrota definitiva anula las resurrecciones de ESA instancia (y solo de ella)"),
    ("MazmorraManager.luau", "revisarCaida",
     ["if alguienVivo then\n\t\tinst.Caido = false\n\t\treturn\n\tend", "inst.Intentos -= 1", "if inst.Intentos <= 0 then", "derrota(inst,", "return", "Resurrecciones.CaidaTotal(jugadoresDe(inst))"],
     ["Resurrecciones.Acortar(", "DerrotaDeInstancia", "AnularResurreccion"],
     "con alguien vivo no se toca nada; con intentos, solo reaparición rápida y reservas imposibles canceladas"),
    ("Combate/Resurrecciones.luau", "Resurrecciones.DerrotaDeInstancia",
     ["coord:AnularResurreccion(player, instancia, CFG.Rapida)", "avisarReanimadores("],
     ["Cargar(", "Forzar(", "LoadCharacter", "Reembolsar", "Cooldown", "Fisicas"],
     "la derrota no lanza otra carga, no reembolsa por su cuenta ni toca recargas"),
    ("Combate/Resurrecciones.luau", "Resurrecciones.CaidaTotal",
     ["if c and c.Estado == \"Reservado\" and not reanimadorPuedeTerminar(c) then", "coord:CancelarReserva(player, \"CaidaTotal\")", "coord:Acortar(player, CFG.Rapida)", "avisarReanimadores("],
     ["AnularResurreccion", "Invalidar", "Cargar(", "Forzar(", "Reembolsar", "Cooldown"],
     "con intentos restantes solo se cancelan las reservas que no se pueden completar"),
    ("Combate/Resurrecciones.luau", "reanimadorPuedeTerminar",
     ["p.Parent == Players", "CombatManager.EstaVivo(co)", "CombatManager.InstanciaDe(co) == caida.Instancia"],
     [],
     "una reserva sigue solo si su reanimador está vivo, conectado y en la instancia"),
    ("Modules/ReglasVida.luau", "ReglasVida.AnularResurreccion",
     ["c.Instancia ~= instancia", "c.Estado == \"Consumida\"", "ReglasResurreccion.Invalidar(c)", "v.Revivible = false", "ReglasVida.Acortar(v, ahora, segundos)"],
     ["v.Carga = nil", "Fisicas", "v.Caida = nil"],
     "anular no toca otras instancias ni consumidas, conserva la muerte (DeathId) y no suelta la carga en curso"),
    ("Modules/ReglasResurreccion.luau", "ReglasResurreccion.Cancelar",
     ["if c.Estado ~= \"Reservado\" then", "return nil, nil", "c.Estado = \"Caido\""],
     ["DeathId ="],
     "cancelar una reserva no toca resurrecciones en curso, consumidas ni inválidas, ni cambia la muerte"),
    ("Pruebas/SimuladorCargas.luau", "SimuladorCargas.Envolver",
     ["if not self.Ctx.EsStudio() then", "return real(jugador)", "local esc = tomar(self, jugador)", "aplicar(self, jugador, esc)"],
     [],
     "fuera de Studio el simulador es la llamada real, sin esperas ni fallas"),
    ("Pruebas/SimuladorCargas.luau", "SimuladorCargas.Programar",
     ["if not self.Ctx.EsStudio() then", "return false, \"SoloStudio\""],
     [],
     "el simulador solo se arma en Studio"),
    ("Combate/Resurrecciones.luau", "Resurrecciones.SimuladorCargas",
     ["if not RunService:IsStudio() then", "return nil"],
     [],
     "el simulador no se entrega fuera de Studio"),
    ("DebugStudio.luau", "DebugStudio.Init",
     ["if not RunService:IsStudio() then", "return", "Instance.new(\"BindableFunction\")", "bindable.Parent = ServerStorage"],
     ["RemoteEvent", "RemoteFunction", "ReplicatedStorage"],
     "los comandos de prueba existen solo en Studio y solo del lado del servidor"),
    ("Combate/Resurrecciones.luau", "Resurrecciones.Reservar",
     ["ReglasVida.Reservar(v, caida, token, ejecutor, ahora(), ttl, CFG.MaxReservas)"],
     ["ReglasResurreccion.Reservar("],
     "las reservas pasan por la regla de la ventana (ReglasVida.Reservar)"),
    ("Modules/CoordinadorVida.luau", "reconciliar",
     ["self.Reconciliando[jugador] = true", "local version = v.Version", "v.Version ~= version", "if not ch.Conectado or not ch.PersonajeEsperado then"],
     [],
     "una reconciliación tardía nunca pisa un estado más nuevo"),
    ("Modules/ReglasVida.luau", "ReglasVida.Validar",
     ["if not ch.HumanoidVivo then", "c.DeathId ~= op.DeathId", "c.Generacion ~= op.GeneracionMuerte"],
     [],
     "nunca confirmar con el Humanoid muerto ni con otra muerte"),
    ("Modules/ReglasResurreccion.luau", "ReglasResurreccion.Invalidar",
     ["if c.Estado == \"Consumida\" then"],
     [],
     "una caída consumida jamás vuelve a estar disponible ni cambia"),
    ("Combate/Resurrecciones.luau", "Resurrecciones.Emergencia",
     ["if activo or degradado then", "coord:FisicaPendiente(player)", "degradado = true", "Players.CharacterAutoLoads = true"],
     [],
     "el modo degradado nunca convive con un coordinador activo ni con cargas propias pendientes"),
    ("Combate/Resurrecciones.luau", "Resurrecciones.Init",
     ["OnInvoke(\"Reaparecer\"", "OnInvoke(\"EspectarObjetivo\"", "activo = true", "xpcall(alEntrar"],
     [],
     "ninguna carga empieza antes del último paso de Init (si algo falla antes, la emergencia es segura)"),
    ("Combate/Resurrecciones.luau", "espectar",
     ["v.Estado ~= \"Caido\"", "SeleccionEspectador.ValidarObjetivo(objetivo, espectables(player))", "player.ReplicationFocus = co.Raiz"],
     [],
     "solo se espectea a compañeros autorizados por el servidor"),
    ("Combate/Resurrecciones.luau", "espectables",
     ["GrupoManager.MiembrosDe(player)", "GetAttribute(\"Sigilo\")", "CombatManager.EstaVivo(c)", "CombatManager.MismaInstancia(c, yo)"],
     [],
     "Party, vivos, sin sigilo y en la misma instancia: ni enemigos ni ocultos"),
    ("Combate/Resurrecciones.luau", "lugarDeVuelta",
     ["Resurrecciones.PosicionSeguraParaReaparecer(caida.Posicion, co, caida.Instancia)"],
     [],
     "no se devuelve a nadie sobre superficies o zonas conocidas como peligrosas"),
    ("Modules/ReglasPosicion.luau", "ReglasPosicion.Motivo",
     ["s.Altura < s.LimiteInferior", "if not s.MismaInstancia then", "if not suelo then", "cfg.MaterialesMortales", "if suelo.Etiquetado then", "not suelo.Anclado", "if s.TechoBajo then", "if s.SinEspacio then", "if s.ZonaProhibida then", "#s.Peligros > 0"],
     [],
     "todas las validaciones del lugar de regreso"),
    ("Combate/ChatarreroManager.luau", "caidoCerca",
     ["Resurrecciones.Candidatas(", "SonRivales"],
     ["MiembrosDe", "EnParty", "enParty"],
     "el Chatarrero revive a quien no sea rival aunque no esté en su Party (regla aprobada)"),
]

# Lo que tiene que seguir existiendo en un archivo (cantidad mínima).
PRESENCIAS_VIDA: list[tuple[str, list[tuple[str, int]], str]] = [
    ("MazmorraManager.luau", [("not Resurrecciones.Reviviendo(player)", 2)],
     "la mazmorra no reubica a un revivido"),
    ("Guerra/ArenaManager.luau", [("if partidaDe[player] then Resurrecciones.PoliticaRapida() else nil", 1)],
     "la Arena reaparece a los 5 s y sin resurrección"),
    ("Guerra/ArchitectWarManager.luau", [("if equipoDe(player) then Resurrecciones.PoliticaRapida() else nil", 1)],
     "la Guerra reaparece a los 5 s y sin resurrección"),
    ("Configs/ReaparicionConfig.luau", [("\"CrackedLava\"", 1), ("\"Water\"", 1)],
     "materiales mortales conocidos del terreno"),
    ("MuerteUI.client.luau", [("jugador.CharacterAdded:Connect(function(personaje: Model)\n\tpersonaje:WaitForChild(\"Humanoid\", 10)\n\trestaurarCamara()", 1)],
     "al aparecer el personaje propio, la cámara vuelve a él"),
]


def regla_reaparicion() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    return revisar_reaparicion(archivos)


# ----------------------------------------------------------------------
# Regla 12: contratos de seguridad de mecanismos y supremas del Asesino
# ----------------------------------------------------------------------
#
# Lo que estos managers hacen depende de instancias de Roblox y no se puede
# ejecutar acá. Esta regla NO es una prueba de juego: comprueba en el texto
# que ciertas garantías sigan escritas donde tienen que estar (una trampa
# oculta no crea piezas; el cobro va antes de abrir; el reclamo se marca antes
# del botín; la prevención de muerte corre antes de bajar la vida...). Si
# alguien las borra o las da vuelta, falla.

SISTEMAS = SERVIDOR / "Systems"


def cuerpo_funcion(texto: str, nombre: str) -> str | None:
    """Cuerpo de `function NOMBRE(`, `local function NOMBRE(` o `NOMBRE = function(`,
    hasta el `end` de su misma sangría."""
    patron = re.compile(
        rf"^(?P<sangria>[ \t]*)(?:local\s+)?(?:function\s+{re.escape(nombre)}\s*\(|{re.escape(nombre)}\s*=\s*function\s*\()",
        re.M,
    )
    m = patron.search(texto)
    if not m:
        return None
    sangria = m.group("sangria")
    fin = re.compile(rf"^{re.escape(sangria)}end\b", re.M).search(texto, m.end())
    return texto[m.start() : fin.end()] if fin else texto[m.start() :]


# (archivo, función, qué tiene que contener [en orden], qué no puede contener, por qué)
CONTRATOS: list[tuple[str, str, list[str], list[str], str]] = [
    ("Combate/CombatManager.luau", "aplicarDanio",
     ["objetivo.Modelo:GetAttribute(\"Invulnerable\") == true", "redirigir and origen == nil and fuente and fuente ~= objetivo", "pcall(redirigir, fuente, objetivo, cantidad, escuela)", "local parte = math.min(porcion, cantidad)", "cantidad -= parte", "aplicarDanio(fuente, guardian, parte, escuela, false, false, nil, imp.Id)", "CombatManager.ImpactoResuelto:Fire(imp)"],
     ["aplicarDanio(fuente, guardian, cantidad", "aplicarDanio(fuente, guardian, porcion"],
     "la redirección reparte el golpe (no lo clona), nunca se vuelve a redirigir una porción redirigida y cada golpe emite su resultado"),
    ("Combate/Resurrecciones.luau", "Resurrecciones.Revivir",
     ["player.Parent ~= Players or vivo(player)", "coord:Revivir(player, caida, token", "Restaurar = function", "co.Modelo ~= personaje", "lugarDeVuelta(caida, co)", "AlTerminar = function"],
     ["LoadCharacterAsync", "caida.Humanoid.Health", "Humanoid.Health = co.Humanoid.MaxHealth\n"],
     "la resurrección pasa por el coordinador (exclusión mutua, validación final) y nunca sube la vida de un Humanoid muerto"),
    ("Combate/Resurrecciones.luau", "comprobar",
     ["PersonajeEsperado = player.Character == personaje", "Humanoid = h ~= nil and h.Parent == personaje", "HumanoidVivo = h ~= nil and h.Health > 0", "DelPersonaje = co ~= nil and co.Modelo == personaje", "== CombatManager.InstanciaDe(co)", "and not vetado(player)"],
     [],
     "la validación final mira el personaje cargado, su combatiente y que esté vivo; no alcanza con que exista un combatiente"),
    ("Combate/Resurrecciones.luau", "alMorir",
     ["coord:Morir(player, personaje, player.Character, caida)"],
     [],
     "una muerte por personaje vigente: un evento tardío de un personaje anterior se descarta"),
    ("Combate/PaladinManager.luau", "revivir",
     ["reservas[c] = nil", "pagarFe(c, hab)", "if devuelto then", "devolverFe(c, f.Fe + extra)", "CombatManager.Reembolsar(c, hab)", "if not lanzando and pendientes == 0 and exitos == 0 then", "pendientes += 1", "permitido(player)", "caida.Instancia == instancia", "Resurrecciones.Revivir(caida, x.Token", "AlTerminar = alTerminar", "pendientes -= 1", "Resurrecciones.Liberar(caida, x.Token)", "lanzando = false", "if revividos == 0 then", "devolverTodo(", "elseif pendientes == 0 and exitos == 0 then"],
     [],
     "revive con la reserva tomada en el casteo, revalida Party e instancia, y si al final no vuelve nadie devuelve Fe, maná y recarga una sola vez"),
    ("Combate/PaladinManager.luau", "redirigir",
     ["g ~= fuente", "CombatManager.EstaVivo(g)", "CombatManager.PuedeAtacarA(fuente, g)", "CombatManager.MismaInstancia(g, objetivo)", "enParty(g, objetivo)"],
     [],
     "solo se redirige a un guardián vivo, atacable por esa fuente (zona, bando), en la misma instancia y en la Party"),
    ("Combate/CombatManager.luau", "cobrar",
     ["titular.Cooldowns[hab.Id] = t + recarga", "hab.Cooldown >= ClassConfig.CooldownLargo", "largos[hab.Id] = t + recarga", "DataManager.SetCooldownLargo(duenio, hab.Id, t + recarga)"],
     [],
     "las recargas de 120/600/1200 s se guardan por SkillId y sobreviven a morir, reconectar y cambiar de clase"),
    ("Combate/PaladinManager.luau", "pagarFe",
     ["ReglasPaladin.ConsumirFe(feDe(p), f.Fe, f.FeAmp)"], ["task.wait", "task.spawn"],
     "la Fe se cobra una sola vez y sin ceder el hilo (dos casts no gastan las mismas cargas)"),
    ("Combate/ChatarreroManager.luau", "caidoCerca",
     ["Resurrecciones.Candidatas("], ["Murio:Connect"],
     "el Chatarrero usa el coordinador compartido de resurrecciones (una caída no se revive dos veces entre clases)"),
    ("Mecanismos/TrampasManager.luau", "TrampasManager.RegistrarMazmorra", [], ["Instance.new", ".Parent ="],
     "una trampa de mazmorra oculta no tiene pieza en el Workspace"),
    ("Mecanismos/TrampasManager.luau", "enviarA", ["Mecanismos.LaVe"], [],
     "a cada cliente solo se le mandan las trampas que ve"),
    ("Mecanismos/DesafiosGanzua.luau", "DesafiosGanzua.Init", ["Ganzua.Validar"], ["Success", "Exito"],
     "el resultado del minijuego lo decide el servidor, nunca un «acerté» del cliente"),
    ("Mecanismos/CerradurasManager.luau", "CerradurasManager.Reclamar", ["Mecanismos.Reclamar", "LootManager.Soltar"], [],
     "el reclamo se marca antes de generar el botín"),
    ("Mecanismos/CerradurasManager.luau", "CerradurasManager.Forzar", ["CobrarDiferido", "Mecanismos.Confirmar"], [],
     "UNLOCK cobra al confirmar, y antes de abrir"),
    ("Combate/CombatManager.luau", "aplicarDanio",
     ["prevencionesMuerte", "EfectosCombate.ResolverGolpe", "h.Health = vidaNueva"], ["h.Health = math.max(0"],
     "la prevención de muerte corre antes de bajar la vida, y nada baja la vida por otro lado"),
    ("Combate/CombatManager.luau", "aplicarEfecto", ["objetivo.Modelo:GetAttribute", "EfectosCombate.EsHostil"], [],
     "una fase protegida rechaza daño y controles"),
    ("Combate/CombatManager.luau", "jerarquiaDe", ["EfectosCombate.RangoDe"], ["ReduccionAturdir"],
     "quién es jefe sale de metadatos explícitos, no de la resistencia al aturdimiento"),
    ("Combate/AsesinoManager.luau", "venenoDetonable", ["EfectosCombate.VenenoDetonable"], [],
     "la política de fuentes del Festín es una sola, la probada"),
    ("Combate/AsesinoManager.luau", "prevenirMuerte", ["ConsumirProteccion"], ["task.wait", "task.delay", ":Wait("],
     "el Legado se consume una vez y sin ceder el hilo"),
    ("Combate/AsesinoManager.luau", "festin", ["ConsumirVenenos", "DanioDirecto"], [],
     "el Festín consume todos los venenos antes de dañar"),
    ("Combate/AsesinoManager.luau", "alResolverGolpe", ["hab.AtaqueBasico", "r.Danio > 0"], [],
     "el Sifón solo cura daño real de ataques básicos"),
    ("Combate/AsesinoManager.luau", "cadena", ["MismaInstancia", "Workspace:Raycast", "AntiCheat.MoverAnclado", "golpeados"], ["AntiCheat.Mover("],
     "la Cadena valida instancia y paredes, mueve por el anti-cheat y no repite golpes"),
    # Gracia anclada (hito D.0): los desplazamientos cortos del Asesino.
    ("Combate/AsesinoManager.luau", "registrarEspeciales", ["lugarDetras(c, objetivo)", "AntiCheat.MoverAnclado"], ["AntiCheat.Mover("],
     "el Paso Sombra mueve con gracia anclada, al destino validado"),
    ("AntiCheat.luau", "AntiCheat.Gracia", ["estado.ancla = nil"], [],
     "un movimiento nuevo (reaparición, viaje) reemplaza el ancla de un desplazamiento anterior"),
    ("AntiCheat.luau", "AntiCheat.GraciaEnSitio", ["AntiCheat.Gracia(", "anterior.Hasta", "estado.ancla = anterior", "Ancla.Nueva(raiz.Position"], [],
     "una gracia sin movimiento (montura) conserva el ancla vigente o ancla en el lugar: no abre una ventana de teletransporte"),
    ("Monetizacion/MonturaManager.luau", "desmontar", ["AntiCheat.GraciaEnSitio"], ["AntiCheat.Gracia("],
     "desmontar no abre una gracia común"),
    ("Monetizacion/MonturaManager.luau", "montar", ["AntiCheat.GraciaEnSitio"], ["AntiCheat.Gracia("],
     "montar no abre una gracia común"),
    ("Combate/CombatManager.luau", "CombatManager.Reembolsar", ["sincronizarMana", "LibroCobros.EsSuRecarga(cobro, titular.Cooldowns[hab.Id])", "titular.Cooldowns[hab.Id] = nil", "LibroCobros.EsSuRecarga(cobro, largos[hab.Id])", "SetCooldownLargo(player, hab.Id, nil)"], [],
     "devolver una habilidad borra también su recarga larga del perfil"),
    ("AntiCheat.luau", "AntiCheat.MoverAnclado", ["AntiCheat.Mover(", "Ancla.Nueva"], [],
     "anclar después de mover (Mover borra el ancla anterior)"),
    # Summoner, hito C: invocación en el motor, atribución y ciclo de vida.
    ("Combate/CombatManager.luau", "puedeAtacar", ["jugadorDe(c), jugadorDe(o)", "pc == po", "return false", "BandoManager.PuedeAtacar(pc, po)"], [],
     "el PvP de una invocación lo resuelve su dueño, y nadie ataca a su propia invocación"),
    ("Combate/CombatManager.luau", "cobrar", ["titularRecarga(c)", "titular.Cooldowns[hab.Id] = t + recarga"], ["c.Cooldowns[hab.Id] = t + recarga"],
     "la recarga de lo que lanza una invocación es del dueño (sobrevive a reemplazos y muertes)"),
    ("Combate/CombatManager.luau", "CombatManager.RegistrarInvocacion", ["not duenio.Player or duenio.EsInvocacion", "c.EsInvocacion = true", "c.Duenio = duenio"], ["RegistrarNpc", "RegistrarSenuelo"],
     "solo un jugador invoca, y la invocación usa su propia API"),
    ("Combate/EnemyManager.luau", "EnemyManager.Init", ["CombatManager.JugadorDe(fuente)", "npc.Amenaza[fuente]", "npc.Aportes[uid]"], [],
     "el aporte de una invocación cobra el dueño; la amenaza queda sobre la invocación"),
    ("Combate/SummonerManager.luau", "invocar", ["CicloInvocacion.Iniciar", "quitarEntidad(player, saliente)", "RegistrarInvocacion", "CicloInvocacion.Confirmar", "CicloInvocacion.Fallar", "CombatManager.Reembolsar"], [],
     "nunca dos entidades: la saliente se va antes de armar; si falla, se reembolsa una sola vez"),
    # Summoner, hito D: órdenes e IA.
    ("Combate/SummonerManager.luau", "SummonerManager.Ordenar", ["IAInvocacion.ValidarOrden(orden)", "SummonerManager.Activa(player)", "CombatManager.PuedeAtacarA(inv, o)", "B.IA.DistanciaEnganche", "GrupoManager.MismoGrupo(player, aliado)"], [],
     "una orden se valida en el servidor: nombre, entidad vigente, objetivo atacable y cercano, aliado del grupo"),
    ("Combate/SummonerManager.luau", "combatienteDe", ["typeof(dato) ~=", "inst:IsA(", "IsDescendantOf(Workspace)", "CombatManager.Obtener(inst)"], [],
     "el objetivo que manda el cliente es un modelo registrado del mundo, nada más"),
    ("Combate/CombatManager.luau", "CombatManager.AutoataqueInvocacion", ["not c.EsInvocacion", "CombatManager.PuedeAtacarA(c, objetivo)", "CombatManager.Controlado(c)", "distancia(c, objetivo) > rango", "hayObstaculo", "aplicarEfecto("], [],
     "el ataque básico de una invocación revalida todo y pasa por la tubería normal de daño"),
    # Summoner, hito E: habilidades del Físico y del Mágico.
    ("Combate/SummonerHabilidades.luau", "embestir", ["CombatManager.PuedeImpactar(c, objetivo)", "destinoEmbestida(c, objetivo)", "Desplazamiento.Mover(c, destino)", "CombatManager.Reembolsar(c, hab)", "aplicarEfectos(c, objetivo, hab, nil)"], [],
     "la Embestida solo carga por un camino libre; si no puede, devuelve lo cobrado y no pega"),
    ("Combate/SummonerHabilidades.luau", "chispa", ["golpeados[actual] = true", "not golpeados[otro]", "CombatManager.PuedeImpactar(c, otro)", "not pared("], [],
     "la Chispa no repite objetivo ni salta a través de paredes"),
    ("Combate/SummonerHabilidades.luau", "singularidad", ["CombatManager.PuedeImpactar(c, e)", "CombatManager.Desplazable(e)", "Desplazamiento.LugarSeguro(e", "Desplazamiento.Mover(e, destino)"], [],
     "la Singularidad no mueve jefes ni a nadie por un camino bloqueado; a un jugador lo mueve el anti-cheat"),
    ("Combate/SummonerHabilidades.luau", "SummonerHabilidades.AlAtacar", ["n >= e.MaxObjetivos", "otro ~= objetivo", "CombatManager.PuedeImpactar(c, otro)"], ["AutoataqueInvocacion"],
     "la explosión de la Sobrecarga tiene tope y no encadena otro ataque básico"),
    ("Combate/SummonerManager.luau", "quitarEntidad", ["SummonerHabilidades.Limpiar(e.Combatiente)", "CombatManager.QuitarInvocacion(e.Combatiente)"], [],
     "una entidad retirada no deja zonas ni estados que sigan actuando"),
    # Summoner, hito F: Buffer y Debuffer.
    ("Combate/SummonerHabilidades.luau", "SummonerHabilidades.Limpiar", ["ZonasCombate.TerminarDe(c)", "CombatManager.QuitarAuras(receptor, fuente)", "receptor.EscudoHasta == d.EscudoHasta", "CombatManager.ReducirEscudo(receptor, d.EscudoDado)"], [],
     "las auras y escudos del Buffer dependen de su entidad: se van con ella"),
    ("Combate/SummonerHabilidades.luau", "grupoCercano", ["po == p or GrupoManager.MismoGrupo(p, po)", "CombatManager.MismaInstancia(c, o)"], [],
     "el apoyo del Buffer es para el dueño y su grupo, en la misma instancia"),
    ("Combate/CombatManager.luau", "statEfectivo", ["AcumulacionAuras.Total(", "ClassConfig.PoliticaAurasRepetidas", "SummonerConfig.AurasNoAcumulables", 'stat ==', "math.max(extra, -ClassConfig.ReduccionDefensaMaxima)"], [],
     "ninguna suma de debuffs baja la defensa más que el tope"),
    ("Combate/CombatManager.luau", "CombatManager.CopiarDebuffs", ["esJefe(hacia)", "b.Porcentaje < 0", "~= prefijo", "b.Porcentaje * escala", "not p.Copia", "not repetida", "copia.Copia = true"], ["copia.Fuente ="],
     "la Plaga copia solo debilitamientos, respeta jefes, no duplica ni roba la autoría, y nunca copia una copia"),
    # Bardo y Bufón (hito B): modificadores genéricos del motor.
    ("Combate/CombatManager.luau", "aplicarDanio", ["objetivo.Modelo:GetAttribute", "m.Absorber", "objetivo.ReduccionHasta > t", "objetivo.Escudo > 0", "prevencionesMuerte"], [],
     "los escudos por escuela van después de la invulnerabilidad y antes del escudo común y de la vida"),
    ("Combate/CombatManager.luau", "intentarHabilidad", ["hab.Deshabilitada", "m.Restriccion", "titularRecarga(c).Cooldowns[hab.Id]", "ejecutar("], [],
     "las restricciones (silencio selectivo, canal) se resuelven antes de cobrar"),
    ("Combate/CombatManager.luau", "cobrar", ["costoDe(c, hab)", "not hab.RecargaExacta", "mod.Recarga", "esAtaque(hab)", "titular.Cooldowns[hab.Id] = t + recarga"], [],
     "la reducción de recarga nunca toca una recarga exacta y se decide al cobrar"),
    ("Combate/CombatManager.luau", "calcularDanio", ["forzado = true", "if forzado then", "m.AnularCriticoForzado", "critico = false", "ClassConfig.MultiplicadorCritico"], [],
     "la Finta solo anula críticos FORZADOS, y antes de multiplicar"),
    ("Combate/CombatManager.luau", "CombatManager.Reembolsar", ["cobrados[c]", "LibroCobros.Tomar(libro, hab.Id, seq", "LibroCobros.Decidir(", "decision ~=", "return false", "c.Mana + cobro.Costo"], ["costoDe(", "hab.CostoMana"],
     "el reembolso devuelve lo cobrado, una vez"),
    ("Combate/CombatManager.luau", "numeroMod", ["pcall(fn", "v == v", "math.clamp(v, minimo, maximo)"], [],
     "un modificador roto, NaN o infinito no cambia nada y siempre queda acotado"),
    ("Combate/BardoBufonManager.luau", "receptores",
     ["GrupoManager.MiembrosDe(p)", "miembros[po] == true", "EsLanzador = o == c",
      "CombatManager.EstaVivo(o)", "CombatManager.MismaInstancia(c, o)", "not pared(",
      "sumar(c)", "CombatManager.AliadosEnRadio",
      "ReglasBardo.Receptores(candidatos, B.RadioBuffParty, B.AlturaBuffParty)"],
     ["afinidadDe(", "f.Afinidad", "Orientacion", "MAGICAL", "PHYSICAL", "Clase", "Raza", "TipoArma", "armaDe"],
     "un canto/baile incluye al Bardo una sola vez, con o sin Party; cada aliado válido del grupo recibe el buff sin filtrado de raza, clase, arma ni afinidad"),
    ("Combate/BardoBufonManager.luau", "aplicarBuff",
     ["local ejes = f.Ejes", "for _, o in receptores(c) do",
      "EstadosBardo.AplicarBuff(e, hab.Id, fuente, t, DURACION)"],
     ["f.Afinidad", "afinidad", "receptores(c,"],
     "la aplicación real itera todos los receptores de Party sin filtrar afinidad"),
    ("Combate/BardoBufonManager.luau", "primeraPared", ["Workspace:Raycast", "FindFirstChildOfClass", "table.insert(lista, modelo)"], [],
     "un personaje en el medio no tapa una pared: se lo excluye y se sigue buscando"),
    ("Combate/BardoBufonManager.luau", "puedeBuff",
     ["if not p or not f or not f.Ejes then", "return nil"],
     ["receptores(", "f.Afinidad", "Orientacion", "MAGICAL", "PHYSICAL",
      "GrupoManager.MiembrosDe", "Postura", "postura"],
     "un Canto o Baile no exige compañeros, afinidad ni composición; el motor sigue validando los requisitos ordinarios"),
    ("Combate/BardoBufonManager.luau", "posturaObsoleta", [], ["SetAttribute", "Reembolsar", "AplicarBuff", "CombatManager.", "posturas"],
     "CambiarPostura obsoleto no cambia estado, no cobra ni lanza nada"),
    ("Combate/BardoBufonManager.luau", "aplicarBuff", ["EstadosBardo.AplicarBuff(e, hab.Id, fuente, t, DURACION)"], ["Cooldown"],
     "la duración del buff es DuracionBuff (120 s), nunca la recarga"),
    ("Combate/BardoBufonManager.luau", "escuelaDe", ["DataManager.GetData(p)", "datos.Equipamiento.ArmaPrincipal", "ItemCatalog[arma.ItemId]", "BardoBufonConfig.EscuelaDe"], ["GetAttribute", "FindFirstChildOfClass"],
     "la escuela del daño sale del perfil del servidor, nunca de una Tool ni de un atributo"),
    ("Combate/BardoBufonManager.luau", "aplicarDebuff", ["CombatManager.PuedeImpactar(c, o)", "CombatManager.AgresionPvP(c, o)", "B.Banquete[rangoDe(o)]", "fila.Desarme", "nuevo.Extra = fila.CuraRecibida"], [],
     "el Banquete usa la matriz por rango (jefes sin desarme y con curas) y cuenta como agresión PvP"),
    ("Combate/BardoBufonManager.luau", "BardoBufonManager.Caos", ["finEstados", "enemigosVisibles(", "continue", "golpear(c, o", "CombatManager.EsJefe(o)", "K.DefensaJefe", "CombatManager.ResultadoControl(o", "o.Modelo:SetAttribute", "math.min(t + K.Persistencia, finEstados)"], ["ControlesInvertidos"],
     "el Caos respeta fases y jefes; la inversión solo si el control entra y nunca más allá de la zona"),
    # Hito L.11 (13/12): reembolsos seguros y cambio de clase.
    ("Combate/CombatManager.luau", "cerrarClaseAnterior", ["generacionClase[player] = (generacionClase[player] or 0) + 1", "LibroCobros.Vaciar(libro)", "cancelarCasteo(c", "antesDeCambiarClase"], ["task.wait", "task.delay", ":Wait("],
     "antes de cambiar de clase: generación nueva, cobros olvidados, casteo cortado y ganchos de clase, sin ceder el hilo"),
    ("Combate/CombatManager.luau", "CombatManager.Init", ["datos.Clase == id", "cerrarClaseAnterior(player)", "DataManager.SetClase(player"], [],
     "ElegirClase cierra la clase anterior antes de cambiarla"),
    ("Combate/BardoBufonManager.luau", "BardoBufonManager.Init", ["CombatManager.RegistrarCambioClase(", "cancelarCanal(c", "GetAttributeChangedSignal", "cancelarCanal(c"], [],
     "la Danza se corta sin reembolso antes del cambio de clase (y como red, al cambiar el atributo)"),
    ("Combate/BardoBufonManager.luau", "serie", ["local generacion = generacionDe(c)", "generacionDe(c) ~= generacion", "escuelaDe(c)"], [],
     "una serie en vuelo se corta si el jugador cambió de clase, aunque haya vuelto"),
    ("Combate/BardoBufonManager.luau", "BardoBufonManager.Finale", ["local generacion = generacionDe(c)", "generacionDe(c) ~= generacion", "escuelaDe(c)"], [],
     "las descargas del Gran Finale se cortan si el jugador cambió de clase"),
    ("Combate/BardoBufonManager.luau", "BardoBufonManager.IniciarCanal", ["Cobro = CombatManager.UltimoCobro(c, hab.Id)", "actual.Id ~= id", "not sigueBardo(c)", "actual.Pulsos += 1"], [],
     "la Danza ata su reembolso a su propio cobro y un pulso de otra clase no hace nada"),
    # Catálogo disponible sin equipamiento manual: las 4 casillas son visuales.
    ("../../ReplicatedStorage/Configs/ClassConfig.luau", "ClassConfig.HabilidadesDisponibles",
     ["if not def or def.BarrasDerivadas then", "for _, h in ClassConfig.HabilidadesVista(claseId) do", "not h.Selector", "table.insert(salida, h.Id)"],
     ["porCategoria[cat]", "BarrasPorClase", "RanurasPorBarra"],
     "todo el catálogo propio está disponible, sin tope por categoría ni listas guardadas"),
    # Mago Elemental: las clases NO elementales siguen viendo su catálogo
    # entero; la elemental, solo el de su elemento (ninguno sin elemento).
    ("../../ReplicatedStorage/Configs/ClassConfig.luau", "ClassConfig.HabilidadesVista",
     ["ClassConfig.LeerVista(clave)", "if not def.Elemental then", "return def.Habilidades", "if elemento then", "if h.ElementId == elemento then"],
     ["BarrasPorClase", "Equipad"],
     "una clase sin elementos ve todo su catálogo; el Mago Elemental solo las diez de su elemento"),
    ("DataManager.luau", "DataManager.Barras", ["ClassConfig.HabilidadesDisponibles(DataManager.ClaveBarras(datos))"],
     ["datos.BarrasPorClase", "datos.Barras)"],
     "DataSync publica todo el catálogo y no lo restringe por un perfil viejo"),
    ("DataManager.luau", "DataManager.ClaveBarras",
     ["DataManager.EstadoElemental(datos)", "ClassConfig.ClaveVista(datos.Clase, estado.Elemento)"],
     ["GetAttribute"],
     "la clave de las barras sale del perfil saneado, nunca de un atributo del cliente"),
    ("DataManager.luau", "DataManager.Consagrar",
     ['datos.Clase ~= "MagoElemental"', "actual.Generacion ~= generacionEsperada", "ReglasElementales.Consagrado(actual, elemento)", "DataManager.Mutar(player"],
     ["task.", "wait(", "GetAttribute", "Cooldowns", ".Mana", "Health", "Inventario", "Equipamiento"],
     "la consagración se escribe atómica contra la generación ofrecida, sin ceder el hilo y sin tocar recargas, maná, vida ni ítems"),
    ("Combate/CombatManager.luau", "intentarHabilidad",
     ["local deshabilitada = hab.Deshabilitada", "if def.Elemental and datos then", "DataManager.EstadoElemental(datos)", "ReglasElementales.Autoriza(true, estado, hab)", "genElemental = estado.Generacion", "EfectosCombate.PuedePagar(c.Mana, costoDe(c, hab))", "GenElemental = genElemental"],
     ["GetAttribute(\"ElementoActivo\")"],
     "el Mago Elemental solo lanza las diez de su elemento del perfil, antes de cobrar, y el casteo recuerda la generación"),
    ("Combate/CombatManager.luau", "completarCasteo",
     ["local genInicio = casteo.GenElemental", "ReglasElementales.Vigente(genInicio", "ReglasElementales.Autoriza(true", '"Cambiaste de elemento: se canceló el hechizo."', "cancelarCasteo(c, cancelar)", "ejecutar(c, hab, casteo.Indice"],
     [],
     "un casteo empezado con otro elemento (o generación) no se completa"),
    ("TemplosElementales.luau", "alResponder",
     ["NetworkBridge.Guard.String(tokenCrudo, 64)", "p.Token ~= token", "validar(player, parte, altar)", "ReglasElementales.Confirmar(p, token", "CombatManager.CancelarCasteo(c", "MagoElementalManager.Limpiar(player)", "DataManager.Consagrar(player, p.Elemento, p.Generacion)", 'player:SetAttribute("ElementoActivo", nuevo.Elemento)', "DataManager.SaveNowAsync(player)"],
     ["GetAttribute(", "task.wait", "Cooldowns", "ReiniciarCooldowns", ".Mana =", "Health =", "Inventario"],
     "la consagración se confirma solo con el token de la oferta, revalidando altar y contexto, y escribe el perfil sin ceder el hilo"),
    ("Combate/CombatManager.luau", "CombatManager.Init",
     ["defNueva.Elemental", "not ElementalTempleConfig.AlgunoHabilitado()", 'NetworkBridge.Fail("NOT_ALLOWED")', "cerrarClaseAnterior(player)"],
     [],
     "sin templos habilitados no se puede elegir el Mago Elemental fuera de las pruebas (quedaría sin poder lanzar nada)"),
    ("../../ReplicatedStorage/Modules/ReglasElementales.luau", "ReglasElementales.Autoriza",
     ["if not elemental then", "if not activo then", "if activo ~= elementoHab then"],
     [],
     "falla cerrada: sin elemento o con otro, no"),
    ("Combate/MagoElementalManager.luau", "centroDe",
     ["ReglasElementales.PuntoAcotado(origen", "math.clamp(p.Y, origen.Y - B.AlturaParty, origen.Y + B.AlturaParty)", "primeraPared(ojos, p, { c.Modelo })", "ZonasCombate.AlSuelo(p"],
     [],
     "el punto apuntado del cliente se acota al alcance y a la altura y se corta en la primera pared"),
    ("TemplosElementales.luau", "validar",
     ["datos.Clase ~= CLASE", "NpcsPrueba.Permitido(player)", "ElementalTempleConfig.ValidarAltar(", "ZoneManager.Viajando(player)", "CombatManager.EnCombate(player)", "(raiz.Position - parte.Position).Magnitude > altar.Radio + 2", "Workspace:Raycast(raiz.Position"],
     [],
     "un altar solo consagra a un Mago Elemental vivo, cerca, viéndolo, fuera de combate y en un altar legítimo para este place"),
    ("Combate/CombatManager.luau", "intentarHabilidad",
     ["def.BarrasDerivadas", "and not hab.Selector", "and not table.find(barrasDe(player, datos), hab.Id)"],
     ["if def.Barras and player and datos and not hab.Selector"],
     "la restricción de barra solo protege a la invocación del Summoner"),
    ("Combate/BarrasManager.luau", "BarrasManager.Init", ['"BarraVisualEditar"'],
     ["BarraAlternar", "BarrasManager.Alternar"],
     "sin endpoint de equipar o desequipar habilidades"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "dibujarHabilidades",
     ['fila,\n\t\t\t\t"Colocar"', "colocarDesdeHabilidades(id)"],
     ["BarraAlternar", "✔ Quitar", "Equipar", "puestas/4"],
     "el panel K solo posiciona tarjetas y no ofrece equipamiento manual"),
    # Dos formas de colocar: + abre K y tocar una fila coloca ahí;
    # K abierto normalmente busca primer hueco visible, nunca reemplaza.
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "usarRanura",
     ["if r.Fila >= 1 and not r.SkillId then",
      "abrirCatalogoParaCasilla(r)"],
     ["BarraAlternar"],
     "un + abre Habilidades sin exigir modo de edicion ni ejecutar la skill"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "empezarPosicion",
     ['if r.Tipo == "Habilidad" and r.Indice <= 0 then', "return true, nil"],
     ["abrirCatalogoParaCasilla("],
     "un atajo de una casilla vacia no abre la ventana K"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "dibujarHabilidades",
     ["Instance.new(\"TextButton\")", "fila.Activated:Connect(function()", "elegirFilaCatalogo(id)"],
     ["✔ Quitar", "BarraAlternar"],
     "un clic en el nombre o la fila de una skill es una seleccion directa cuando K se abrio desde +"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "elegirFilaCatalogo",
     ["seleccionParaCatalogo", 'pedir("AsignarVacia", destino.Fila, destino.Slot, id)', "cerrarCatalogoDespuesDeColocar()"],
     ["BarraAlternar", "usarHabilidad"],
     "elegir desde + coloca solo en hueco original, cierra K y no lanza habilidades"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "colocarDesdeHabilidades",
     ["BarrasVisuales.PrimerHueco(", 'Avisos.Mostrar("No hay casillas vacías disponibles en las barras visibles.", "Error")', 'pedir("ColocarPrimera", id)'],
     ['pedir("Asignar", sel.Fila', "usarHabilidad"],
     "el boton Colocar del menu K elige primer hueco o avisa si no hay ninguno"),
    ("../../ReplicatedStorage/Modules/BarrasVisuales.luau", "BarrasVisuales.PrimerHueco",
     ["v.Visibles", "i.Derivada", "i.Slots1", "v.Filas[fila][slot] == nil"],
     [],
     "primer hueco respeta orden y visibilidad sin pisar la barra derivada"),
    ("../../ReplicatedStorage/Modules/BarrasVisuales.luau", "BarrasVisuales.Aplicar",
     ['p.Accion == "ColocarPrimera"', "BarrasVisuales.PrimerHueco(", 'return nil, "SIN_ESPACIO"',
      'p.Accion == "AsignarVacia"', 'return nil, "OCUPADA"'],
     [],
     "el servidor selecciona primer hueco y valida destinos aun si otro cambio llego antes"),
    # Pociones como tarjetas de la barra (13/12): identidad del tipo,
    # propiedad verificada en servidor y uso por el remoto de inventario.
    ("../../ReplicatedStorage/Modules/BarrasVisuales.luau", "BarrasVisuales.PocionDeTarjeta",
     ['local def = ItemCatalog[itemId]', 'def.Tipo == "Consumible"',
      'string.sub(itemId, 1, 6) == "Pocion"'],
     ["UsarItem", "Inventario.Slots"],
     "solo una pocion real del catalogo genera una referencia permitida"),
    ("../../ReplicatedStorage/Modules/BarrasVisuales.luau", "BarrasVisuales.TarjetaValida",
     ["BarrasVisuales.Tarjeta(claseId, referencia)", "BarrasVisuales.PocionDeTarjeta(referencia)"],
     ["Equipamiento", "DataManager"],
     "la disposicion admite habilidades de la clase y pociones validas, no materiales o UIDs"),
    ("Combate/BarrasManager.luau", "BarrasManager.EditarVisual",
     ['BarrasVisuales.PocionDeTarjeta(pedido.SkillId)',
      'for _, item in inventario.Slots do', 'item.ItemId == itemId',
      'item.Cantidad > 0', 'BarrasVisuales.Aplicar('],
     ['NetworkBridge.Client.Fire("UsarItem"'],
     "el servidor exige al menos una pocion real al crear el acceso rapido"),
    ("../../StarterPlayer/StarterPlayerScripts/InventarioUI.client.luau", "empezarArrastre",
     ["Enum.UserInputType.MouseButton1", "Enum.UserInputType.Touch", "arrastre ="],
     ["NetworkBridge.Client.Invoke"],
     "la mochila permite arrastrar con mouse o pantalla tactil"),
    ("../../StarterPlayer/StarterPlayerScripts/InventarioUI.client.luau", "terminarArrastre",
     ['BarrasVisuales.ReferenciaPocion(item.ItemId)',
      'EventosCliente.SoltarPocionEnBarra:Fire(referencia, pos)'],
     ['NetworkBridge.Client.Fire("UsarItem"'],
     "arrastrar una pocion a la barra avisa localmente sin gastarla ni moverla"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "ranuraTarjeta",
     ["BarrasVisuales.PocionDeTarjeta(id)", 'if itemId then "Pocion" else "Habilidad"',
      "r.Fila, r.Slot, r.SkillId", "r.Nombre.Text"],
     ['NetworkBridge.Client.Fire("UsarItem"'],
     "la tarjeta se renderiza como pocion con tipo propio, no como skill"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "tarjetasDeBarras",
     ['(r.Tipo == "Habilidad" or r.Tipo == "Pocion")'],
     [],
     "pociones participan de todos los destinos del HUD"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "refrescarRanura",
     ['cantidadItem(r.ItemId)', 'r.Costo.Text = `x{n}`'],
     [],
     "las cantidades se sincronizan desde todas las pilas del inventario"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "empezarPosicion",
     ['(r.Tipo == "Habilidad" or r.Tipo == "Pocion")',
      'if r.Tipo == "Pocion" then', 'usarRanura(r)'],
     [],
     "teclado puede utilizar una pocion puesta como tarjeta"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "usarRanura",
     ['elseif r.Tipo == "Pocion" and r.ItemId then', 'usarPocion(r.ItemId)'],
     [],
     "pocion hace uso de UsarItem por la ruta existente"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "pocionConRecarga",
     ["ItemCatalog[itemId]", "ConsumiblesConfig.Definiciones[itemId]", "def.Consumo", "efecto.Instantaneo == true"],
     ["UsarHabilidad", "BarraAlternar"],
     "el cooldown client de pociones coincide con los consumibles instantaneos del servidor"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "listoEn",
     ['r.Tipo == "Pocion"', 'pocionConRecarga(r.ItemId)'],
     [],
     "las pociones de efectos temporales no muestran falsos cooldowns"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "dibujarRecarga",
     ["fijarRecarga(r,"],
     [],
     "la tarjeta de pocion sigue usando el indicador de recarga"),
    # Barras expandibles (13/12): la presentación no altera permisos de clase.
    ("Combate/BarrasManager.luau", "BarrasManager.EditarVisual", ["DataManager.GetData(player)", "local clase = DataManager.ClaveBarras(datos)", "claseEsperada ~= clase", "BarrasVisuales.Aplicar(clase", "DataManager.SetBarrasVisuales(player, clase, nueva)"], ["SetBarras(", "BarrasPorClase", "FireAllClients"],
     "las barras visuales se guardan en la clase de la sesión, validadas, sin tocar lo equipado ni replicar a otros"),
    ("Combate/BarrasManager.luau", "BarrasManager.Init", ["BarrasVisuales.LeerPedido", "not claseEsperada or not pedido", "ultimoVisual[player]", "BarrasManager.EditarVisual(player"], [],
     "el remote valida el pedido y limita la frecuencia antes de editar"),
    ("DataManager.luau", "DataManager.SetBarrasVisuales", ["DataManager.Mutar(player", "datos.BarrasVisualesPorClase = mapa"], ["BarrasPorClase =", "SetAsync", "UpdateAsync"],
     "las barras visuales van al perfil de ProfileStore, por clase, sin DataStore aparte"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "usarRanura", ["if editando then", "elegirTarjeta(r)", "return", "if not r.Ejecutable then", "usarHabilidad(r.Indice)"], [],
     "editando, tocar una tarjeta solo la elige; el uso no depende del loadout visual"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "armarExtras", ["table.clear(tarjetasExtra)", "ranuraTarjeta("], ["BindAction", "RenderStepped", "Heartbeat", "KeyCode"],
     "las filas 2-6 no crean teclas ni bucles por frame: solo tarjetas"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "pedir", ["if not editando or enVuelo or not clase then", "NetworkBridge.Client.Invoke"], ["armarBarra", "SetAttribute"],
     "el cliente pide y espera lo guardado: sin optimismo local"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "dibujarRecarga", ["listoEn(r)", "texto ~= r.UltimoTexto", "r.Cuenta.Text = texto"], ["Instance.new", ":Connect("],
     "la recarga se dibuja sin crear objetos y sin reescribir el texto en cada frame"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "ranuraTarjeta", ["BarrasVisuales.Indice(clase, id)", "BarrasVisuales.Ejecutable(clase, id, fila, equipadas)"], [],
     "la tarjeta usa el índice de la habilidad (recarga compartida por SkillId) y marca lo no equipado"),
    # Candado grafico: con cierre no se puede agregar, borrar, alternar
    # ni modificar la cantidad de barras. K sigue disponible para consulta.
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "dibujarControles",
     ['botonMas.Visible = editando', 'botonMenos.Visible = editando and visiblesActuales > 1',
      'botonEditar:SetAttribute("Bloqueada", not editando)',
      'arcoCandado.Position = if editando then',
      'arcoCandado.Rotation = if editando then 29 else 0'],
     ['botonEditar.Text = if editando then'],
     "el candado grafico abre y cierra el HUD y oculta los controles de filas"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "refrescarRanura",
     ['r.Nombre.Text = if editando then "+" else ""',
      'r.Boton.Active = editando', 'r.Boton.Selectable = editando'],
     ['r.Nombre.Text = "+"'],
     "los huecos ocultan + y no toman clics ni foco cuando esta bloqueado"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "ranuraTarjeta",
     ['r.Boton.Active = editando', 'r.Boton.Selectable = editando',
      'Enum.UserInputType.MouseButton2', 'if editando then', 'quitarTarjeta(r)'],
     ['UsarHabilidad'],
     "las casillas vacias y el clic derecho solo se editan con candado abierto"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "abrirCatalogoParaCasilla",
     ['if not editando or not def', 'return', 'ventanaHab.Visible = true'],
     [],
     "el + no abre K para agregar cuando el candado esta cerrado"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "dibujarHabilidades",
     ['fila.Active = editando', 'fila.Selectable = editando',
      'colocar.Visible = editando', 'colocar.Active = editando'],
     [],
     "K en modo bloqueado se limita a consultar las habilidades"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "elegirFilaCatalogo",
     ['if not editando or not seleccionParaCatalogo then'],
     [],
     "el clic en la fila no puede colocar cuando esta bloqueado"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "colocarDesdeHabilidades",
     ['if not editando then', 'return', 'BarrasVisuales.PrimerHueco('],
     [],
     "el boton Colocar no agrega skills si esta bloqueado"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "pedir",
     ['if not editando or enVuelo or not clase then',
      'NetworkBridge.Client.Invoke("BarraVisualEditar"'],
     [],
     "todos los pedidos de edicion visual deben pasar por la guarda central"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "quitarTarjeta",
     ['if not editando or not r.SkillId then', 'solicitarVaciado('],
     ['UsarHabilidad'],
     "el clic derecho no quita una habilidad con candado cerrado"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "cerrarEditor",
     ['limpiarArrastre()', 'editando = false',
      'seleccion = nil', 'seleccionParaCatalogo = false',
      'ventanaHab.Visible = false', 'ContextActionService:UnbindAction(ACCION_B_EDITOR)',
      'armarBarra()'],
     ['pedir('],
     "bloquear cancela arrastres y seleccion sin emitir pedidos"),
    # Vaciado de casilla por clic derecho y por arrastre exterior (13/12).
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "ranuraTarjeta", ["Enum.UserInputType.MouseButton2", "quitarTarjeta(r)"], ["BarraAlternar", "UsarHabilidad"],
     "el clic derecho sobre una skill solo quita su tarjeta en LIBRE, nunca al estar FIJA"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "soltarArrastre", ["if cancelado or not editando or not origen then", "if not destino then", "solicitarVaciado(origen.Fila, origen.Slot, origen.SkillId)"], ["BarraAlternar", "usarHabilidad"],
     "soltar fuera quita únicamente una tarjeta, nunca en una cancelación del input"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "solicitarVaciado", ["BarrasVisuales.VaciarTarjeta(", "pedir(table.unpack(args))"], ["UsarHabilidad", "BarraAlternar", "SetAttribute"],
     "el clic derecho y el drop exterior usan un pedido validado por servidor, sin ejecutar ni equipar"),
    # Barras expandibles: arrastrar y soltar (13/12).
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "soltarArrastre", ["ArrastreTarjetas.Soltar(arrastre)", "limpiarArrastre()", "if not era then", "evaluarArrastre(origen, destino)", "pedir(table.unpack(args))"], ["SetAttribute", "BarrasVisualesPorClase", "usarHabilidad", "UsarHabilidad"],
     "soltar pide al servidor lo que valida la regla pura; nunca guarda solo en el cliente ni lanza una habilidad"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "limpiarArrastre", ["ArrastreTarjetas.Cancelar(arrastre)", "c:Disconnect()", "table.clear(conexionesArrastre)", "f:Destroy()", "desmarcar("], [],
     "cancelar un arrastre corta conexiones, destruye la tarjeta flotante y quita los velos"),
    # 22/12: la condición y el estado de inicio viven en iniciarArrastre, que
    # usan presionar (mouse, dedo) y la QA de Studio; ninguno la saltea.
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "iniciarArrastre", ["if not editando", "VentanaManager.Ocupado()", "ArrastreTarjetas.Presionar("], ["UsarHabilidad", "usarHabilidad"],
     "el arrastre solo existe editando y nunca durante una operación de ventana"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "presionar", ["iniciarArrastre(", "UserInputService.InputChanged:Connect", "UserInputService.InputEnded:Connect"], ["UsarHabilidad", "usarHabilidad", "ArrastreTarjetas.Presionar("],
     "el arrastre pasa por iniciarArrastre y sus conexiones globales viven mientras dura"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "cerrarEditor", ["limpiarArrastre()", "editando = false"], [],
     "cerrar el editor cancela el arrastre"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "armarBarra", ["cancelarArrastre()"], [],
     "rearmar las barras cancela un arrastre en curso (no quedan tarjetas fantasma)"),
    # Barra centrada sin el bloque F/5/6/G (13/12).
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "armarBarra",
     ["if b < (def.Barras or 4) then", "separador()",
      "armarExtras(vista, equipadas)", "refrescarRanuras()", "ubicarHud()"],
     ['extra("Parry"', 'extra("Pocion"', 'extra("Montura"',
      'ranuraMontura =', 'local function extra('],
     "la barra principal contiene solo habilidades, sin cuatro tarjetas ni separador final"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "ubicarHud",
     ["grilla.FillDirectionMaxCells = 4", "barraAccion.AnchorPoint = Vector2.new(0.5, 1)",
      "barraAccion.Position = UDim2.new(0.5, 0, 1, -150)",
      "fila.FillDirection = Enum.FillDirection.Horizontal",
      "barraAccion.Position = UDim2.new(0.5, 0, 1, -12)"],
     ["UDim2.new(0, 12, 1, -150)", "UDim2.new(1, -12, 1, -150)"],
     "la barra de habilidades queda anclada al centro en PC y movil"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "ubicarExtras",
     ["barrasExtra.AnchorPoint = barraAccion.AnchorPoint",
      "controlBarras.AnchorPoint = Vector2.new(if zurdo then 0 else 1, 1)",
      "barrasExtra.AnchorPoint = Vector2.new(0, 1)",
      "local izquierda = if conBarras then -anchoBarra / 2",
      "UDim2.new(0.5,"],
     [],
     "barras superiores y candado siguen a la barra principal centrada"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "usarPocion",
     ["NetworkBridge.Client.Fire("],
     [],
     "las pociones conservan su accion de servidor tras retirar las tarjetas"),
    ("../../StarterPlayer/StarterPlayerScripts/CombatClient.client.luau", "armarExtras",
     ["local r =", "ranuraTarjeta(", "table.insert(tarjetasExtra, r)"],
     ["casillaVacia(", "if not id and not editando then"],
     "los huecos de las barras extra son tarjetas clicables, no frames inertes"),
    ("../../StarterPlayer/StarterPlayerScripts/BardoBufonUI.client.luau", "activarInversion", ["cm.moveFunction", "ControlCaos.InvertirVector", "cm.moveFunction = moveInvertido"], ["CurrentCamera", "NetworkBridge", "UserInputService"],
     "la inversión envuelve la moveFunction del ControlModule: sin cámara, sin remotes, sin tocar otras entradas"),
    ("../../StarterPlayer/StarterPlayerScripts/BardoBufonUI.client.luau", "restaurarInversion", ["controles.moveFunction == moveInvertido", "controles.moveFunction = moveOriginal"], [],
     "al restaurar no se pisa lo que otro sistema haya cambiado"),
    ("Combate/BardoBufonManager.luau", "cancelarCanal", ["if not canal then", "canales[c] = nil", "ReglasBardo.ReembolsoCanal(canal.Pulsos, efectiva)", "CombatManager.Reembolsar(c, canal.Hab, canal.Cobro)", "c.Modelo:SetAttribute"], [],
     "el canal se cancela una vez y solo devuelve el costo si no llegó a pegar"),
    ("Combate/BardoBufonManager.luau", "serie", ["CombatManager.PuedeActuar(c)", "escuelaDe(c)", "CombatManager.PuedeImpactar(c, o)", "pared("], [],
     "cada golpe de una serie revalida control, arma, objetivo y pared"),
    # Bardo, hito K: costo efectivo y concurrencia.
    ("Combate/CombatManager.luau", "costoDe", ["mods(c, hab.Id).Costo", "m.Costo", "EfectosCombate.CostoEfectivo(hab.CostoMana, factor)"], [],
     "el costo efectivo se calcula en un solo lugar"),
    ("Combate/CombatManager.luau", "intentarHabilidad", ["EfectosCombate.PuedePagar(c.Mana, costoDe(c, hab))", "ejecutar("], ["hab.CostoMana", "task.wait", ":Wait("],
     "se valida con el costo EFECTIVO y sin ceder el hilo antes de ejecutar"),
    ("Combate/CombatManager.luau", "ejecutar", ["EfectosCombate.PuedePagar(c.Mana, costoDe(c, hab))", "cobrar(c, hab, t)"], ["hab.CostoMana", "task.wait", ":Wait("],
     "al ejecutar (fin del casteo) se revalida y se cobra el mismo costo, sin ceder el hilo"),
    ("Combate/CombatManager.luau", "ejecutar", ["EfectosCombate.PuedePagar(c.Mana, costoDe(c, hab))", "if c.Casteo then", "c.Casteo = nil", "emitir(c.Raiz.Position", "cobrar(c, hab, t)"], [],
     "si al terminar un casteo ya no alcanza el maná, el casteo se cierra del todo (revisión del hito K)"),
    ("Combate/CombatManager.luau", "cobrar", ["local costo = costoDe(c, hab)", "c.Mana -= costo", "LibroCobros.Anotar(", "costo,", "datos.Clase", "generacionClase[duenio]", "t + recarga"], ["hab.CostoMana", "task.wait"],
     "se cobra exactamente el costo efectivo y se anota para el reembolso"),
    ("Combate/CombatManager.luau", "CombatManager.CobrarDiferido", ["EfectosCombate.PuedePagar(c.Mana, costoDe(c, hab))", "cobrar(c, hab, t)"], ["hab.CostoMana"],
     "el cobro diferido también usa el costo efectivo"),
    ("Combate/BardoBufonManager.luau", "aplicarDebuff", ["ReglasBardo.ClasificarDebuff(id, CombatManager.ResultadoControl(o, tipo))", "return", "EstadosBardo.AplicarDebuff"], [],
     "un debuff se clasifica (resistido/bloqueado) ANTES de anotarlo: lo resistido no deja marca"),
    ("Combate/CombatManager.luau", "CombatManager.ResultadoControl", ["vivo(c)", "c.Modelo:GetAttribute", "inmuneControl(c)", "EfectosCombate.InmunePorRango"], [],
     "el resultado de un control usa las mismas condiciones que el motor"),
    # Bardo, hito K.4: el empuje resistible solo donde hay empuje.
    ("Combate/CombatManager.luau", "aplicarEfecto", ["efecto.Fuerza * CombatManager.FactorEmpuje(objetivo)"], [],
     "el empuje del motor consulta la resistencia al empuje"),
    ("Combate/Desplazamiento.luau", "Desplazamiento.Mover", ["AntiCheat.MoverAnclado"], ["FactorEmpuje", "Empuje"],
     "un desplazamiento validado (propio, teletransporte, retroceso de otra clase) no pasa por la resistencia al empuje"),
    ("AntiCheat.luau", "AntiCheat.MoverAnclado", ["AntiCheat.Mover(player, destino, segundos)"], ["FactorEmpuje"],
     "los movimientos administrativos y de anticheat no se resisten"),
    # Revisión independiente (hito J).
    ("Combate/CombatManager.luau", "marcarCombate", ["c.EsInvocacion and duenio", "duenio.UltimoCombate = t"], [],
     "la pelea de la invocación pone en combate al dueño"),
    ("Combate/CombatManager.luau", "CombatManager.AgresionPvP", ["jugadorDe(c), jugadorDe(o)", "pc ~= po", "BandoManager.AlAtacar(pc, po)"], [],
     "la regla del Violeta vale para lo que pega una invocación"),
    ("Combate/CombatManager.luau", "CombatManager.AutoataqueInvocacion", ["CombatManager.AgresionPvP(c, objetivo)", "aplicarEfecto("], [],
     "el ataque básico de una invocación aplica la regla del Violeta antes de pegar"),
    # Summoner, hito K.1: navegación.
    ("Combate/SummonerManager.luau", "caminoLibre", ["paramsCamino.RespectCanCollide", "Workspace:Raycast(", "math.clamp(math.ceil(largo / 4), 1, 12)", "ReglasInvocacion.DesnivelMaximo"], [],
     "el camino directo respeta la colisión y exige suelo sin pozos ni cornisas"),
    ("Combate/SummonerManager.luau", "moverHacia", ["Nav.Avance(", "Nav.Decidir(", "inv.Humanoid:MoveTo(inv.Raiz.Position)", "Nav.Gastar(e.PresupuestoPropio, t) and Nav.Gastar(presupuestoRutas, t)", "pedirRuta(", "B.IA.DistanciaSeguir * 2", "Nav.RecuperacionFallida("], ["ComputeAsync"],
     "la ruta se pide con presupuesto propio y global, la entidad se frena mientras espera y la reubicación es la excepción"),
    ("Combate/SummonerManager.luau", "pedirRuta", ["Nav.Pedir(", "task.spawn(", "ComputeAsync", "Nav.Termino(e.Nav)", "vigente ~= e", "Nav.Responder(e.Nav, numero"], [],
     "una ruta que llega tarde para otra entidad o con otro número se descarta"),
    ("Combate/SummonerManager.luau", "reubicar", ["CombatManager.InstanciaDe(duenio) ~= e.Instancia", "SummonerManager.Retirar(player)", "lugarDeAparicion(duenio)", "Nav.Recuperado("], [],
     "la recuperación va a un lugar con suelo junto al dueño y nunca a otra instancia"),
    ("Combate/SummonerManager.luau", "pasoIA", ["CombatManager.InstanciaDe(duenio) ~= e.Instancia", "SetNetworkOwner(nil)", "Nav.CambiarClave("], [],
     "cambiar de instancia retira la entidad; la física es del servidor; cambiar de objetivo u orden cancela la ruta"),
    # Summoner, hito K.4: skins sincronizadas.
    ("DataManager.luau", "DataManager.ElegirSkinSummoner", ["SummonerConfig.ResolverEleccion(", "DataManager.Mutar(player,"], ["datos.SummonerSkins ="],
     "la skin se valida y se guarda por Mutar, que avisa al cliente"),
    # Summoner, hito K.3: estado para el panel.
    ("Combate/SummonerManager.luau", "quitarEntidad", ["soltarNavegacion(e)", "mandarFin(player, e.Generacion)"], [],
     "retirar la entidad avisa al panel (Fin de esa generación)"),
    ("Combate/SummonerManager.luau", "mandarFoto", ["EstadoInvocacion.Foto(", "summonId(player, e.Generacion)", "camposDe(player, e)"], [],
     "la foto del panel la arma el servidor con el id y la generación de la entidad vigente"),
    # Summoner, hito K.5: zonas y lugar de aparición.
    ("Combate/SummonerManager.luau", "lugarDeAparicion", ["RespectCanCollide = true", "ReglasInvocacion.Candidatos(", "Workspace:Raycast(origen, punto - origen", "ReglasInvocacion.Elegir("], [],
     "la entidad no aparece del otro lado de una pared ni sin suelo"),
    ("Combate/SummonerManager.luau", "puedeInvocar", ["invocacionPermitida(c)", "CicloInvocacion.PuedeIniciar("], [],
     "en una zona o área sin invocaciones se rechaza antes de cobrar"),
    ("Combate/SummonerManager.luau", "pasoIA", ["invocacionPermitida(duenio)", "SummonerManager.Retirar(player)"], [],
     "entrar a una zona sin invocaciones retira la entidad"),
    ("Combate/EnemyManager.luau", "pensar", ["CombatManager.FactorCadencia(c)"], [],
     "la lentitud de ataque estira la cadencia de los NPC"),
    # Summoner, hito G: personales y recargas.
    ("Combate/SummonerManager.luau", "transferir", ["SummonerManager.Retirar(player)", "CombatManager.Reembolsar(c, hab)", "FraccionManaSacrificio", "math.floor(vida) - 1", "costo < 1", "c.Humanoid.Health = vida - costo", "CombatManager.Curar(c, inv, costo)"], [],
     "el Sacrificio consume la entidad antes de dar maná; la Cura nunca mata al dueño ni transfiere de más"),
    ("Combate/SummonerManager.luau", "puedeSobrecargar", ["s.Hasta > ahora()"], [],
     "la Sobrecarga del Nexo no se apila"),
    ("Combate/SummonerManager.luau", "enSobrecarga", ["e.Combatiente == inv", "s.Generacion == e.Generacion", "s.Hasta > ahora()"], [],
     "la Sobrecarga solo vale para la entidad y la generación en que se lanzó"),
    ("Combate/SummonerManager.luau", "escalarCosmetico", ["p ~= raiz"], [],
     "la escala visual no toca la raíz (hitbox)"),
    ("Combate/CombatManager.luau", "cobrar", ["c.EsInvocacion", "factorRecargaInvocacion(c, hab)", "ClassConfig.GCDMinimo, recarga * f"], [],
     "el ×0,5 de la Sobrecarga es solo para lo que lanza la invocación, al cobrar y con piso"),
    # Summoner, hito H: barras derivadas en el servidor.
    ("Combate/CombatManager.luau", "intentarHabilidad", ["not hab.Selector", "barrasDe(player, datos)", "lanzadorInvocacion(player, hab)"], [],
     "las barras las decide el servidor (derivadas para el Summoner) y una habilidad de entidad la lanza la entidad"),
    # Arquero, hito B: tensión, munición y proyectiles.
    ("Combate/ArqueroManager.luau", "puedeDisparar", ["armaDe", "DireccionValida", "HasItem", "HayLugar"],
     ["RemoveItem", "AddItem", "Tension.Soltar", "Lanzar("],
     "revisar antes de cobrar no gasta munición, no suelta la cuerda ni dispara"),
    ("Combate/ArqueroManager.luau", "disparar",
     ["Tension.Soltar", "pcall", "cobrarYLanzar", "Tension.Confirmar", "if not estado.Devuelto", "devolver"], [],
     "se suelta una vez, la cuerda sale siempre de Releasing y un error devuelve una sola vez"),
    ("Combate/ArqueroManager.luau", "cobrarYLanzar",
     ["DataManager.RemoveItem", "Municion.Anotar", "estado.Id", "ProyectilesManager.LanzarGrupo", "not ids", "elseif listaBallesta"], [],
     "se cobra al confirmar, se anota el cobro y la ballesta solo gasta su recarga si salió una flecha"),
    ("Combate/ProyectilesManager.luau", "avanzar", ["CombatManager.ImpactoBalistico", "Balistica.ResolverToques", "p.Golpeados"], ["aplicarDanio", "Humanoid", "TakeDamage"],
     "el impacto pasa por CombatManager y no se repite sobre el mismo objetivo"),
    ("Combate/ProyectilesManager.luau", "validar",
     ["EstaVivo", "Balistica.Finito", "c.Raiz.Position", "paramsSalida.RespectCanCollide", "Workspace:Raycast(pecho"], [],
     "el origen es la raíz del tirador y una flecha no nace del otro lado de una pared pegada a él"),
    ("Combate/ProyectilesManager.luau", "ProyectilesManager.LanzarGrupo", ["HayLugar(c, #lista)", "validar(o)", "crear(o"], [],
     "el abanico sale entero o no sale: presupuesto y validación de todas antes de crear la primera"),
    ("Combate/ProyectilesManager.luau", "ProyectilesManager.Lanzar", ["LanzarGrupo"], ["crear("],
     "un disparo suelto pasa por las mismas validaciones que el grupo"),
    ("Combate/Desplazamiento.luau", "Desplazamiento.LugarSeguro",
     ["cuerpoDe(c)", "GetPartBoundsInBox(CFrame.new(desde)", "Workspace:Raycast", "Workspace:Blockcast", "Workspace:Blockcast", "GetPartBoundsInBox(CFrame.new(apoyado)"], [],
     "no se parte desde adentro de una pared, el camino se barre con el ancho del cuerpo ida y vuelta, hay suelo y el cuerpo entra apoyado en él"),
    ("Combate/Desplazamiento.luau", "Desplazamiento.Mover", ["AntiCheat.MoverAnclado", "Anchored", "PivotTo"], [],
     "a un jugador se lo mueve con gracia anclada al destino; a un NPC anclado no se lo mueve"),
    ("AntiCheat.luau", "muestrear", ["estado.ancla", "devolverA(raiz, ancla.Pos)", "ahora < estado.graciaHasta"], [],
     "durante una gracia anclada, alejarse del destino devuelve al jugador antes de aceptar la posición"),
    ("Combate/ProyectilesManager.luau", "crear", ["table.insert(vivos", "pcall(function", "CombatManager.EmitirVisual"], [],
     "un fallo del visual no devuelve la munición de una flecha que ya vuela"),
    ("Combate/ArqueroManager.luau", "puedeVoltereta", ["Inmovil", "destinoVoltereta"], ["Mover("],
     "la Voltereta se rechaza antes de cobrar si el destino no es seguro, sin mover nada"),
    ("Combate/ArqueroManager.luau", "retroceder", ["CombatManager.Desplazable", "Geometria.DestinosRetroceso", "Desplazamiento.LugarSeguro", "Desplazamiento.Mover"], ["AssemblyLinearVelocity"],
     "el retroceso respeta inmunidades, busca un destino seguro y no es un empujón físico"),
    ("NpcManager.luau", "comprar", ["saldo < total", "DataManager.AddItem", "SpendGold", "DataManager.RemoveItem"], ["task.wait", "task.delay"],
     "la compra a un NPC verifica saldo, entrega todo o nada, cobra sin ceder el hilo y deshace si el cobro falla"),
    # Arquero, hito E.2: desarme, barreras, Zen, Baliza.
    ("Combate/CombatManager.luau", "intentarHabilidad", ["CombatManager.Desarmado(c)", "EfectosCombate.BloqueadaPorDesarme", "armaInvalida"], [],
     "el desarme se aplica en el servidor, antes de cobrar, a las acciones de arma"),
    ("Combate/CombatManager.luau", "CombatManager.AtaqueNpc", ["CombatManager.Desarmado(npc)", "hayBarrera", "aplicarDanio"], [],
     "un NPC desarmado no golpea y una barricada en el medio frena su golpe"),
    ("Combate/CombatManager.luau", "intentarParry", ["CombatManager.Desarmado(c)", "c.ParryHasta ="], [],
     "sin arma ni escudo no hay parry"),
    ("Combate/CombatManager.luau", "CombatManager.Desarmar", ["InmunePorRango", "inmuneControl", "desarmados[c] ="], ["DataManager", "Equipamiento", "Unequip"],
     "desarmar respeta jefes e inmunidad y nunca toca el equipo"),
    ("Combate/CombatManager.luau", "CombatManager.Desplazable", ["inmunesEmpuje[c]"], [],
     "la inmunidad al empuje frena el retroceso"),
    ("Combate/ArqueroManager.luau", "lugarMuro",
     ["Workspace:Raycast", "Workspace:Raycast", "GetPartBoundsInBox", "CombatManager.Obtener", "pieza:GetAttribute", "GetPartBoundsInBox", "CercaDePuerta", "M.Paso", "not libre"], [],
     "el muro necesita suelo, no se mete en paredes, no atrapa a nadie, no va en puertas ni zonas prohibidas ni sirve de escalón"),
    ("Combate/ArqueroManager.luau", "puedeMuro", ["murosVivos", "lugarMuro"], ["Instance.new"],
     "límite por jugador y lugar válido antes de cobrar"),
    ("Combate/ArqueroManager.luau", "levantarMuro", ["lugarMuro", "Instance.new", "RegistrarBarrera", "task.delay", "Destroy"], [],
     "el muro es temporal, frena a los NPC y se destruye solo"),
    ("Combate/ArqueroManager.luau", "zen", ["AplicarFactorVelocidad(c, FACTOR_ZEN", "InmuneEmpuje", "AcelerarAtaques"], ["Inmovilizar(", "PrefijoRalentizar"],
     "la inmovilidad del Zen es voluntaria (no es un control hostil ni una ralentización purificable)"),
    ("Combate/ArqueroManager.luau", "terminarZen", ["QuitarFactorVelocidad(c, FACTOR_ZEN", "InmuneEmpuje(c, 0)", "AcelerarAtaques(c, 1, 0)"], [],
     "al cambiar de clase o desconectarse, el Zen no deja nada activo"),
    ("Combate/ArqueroManager.luau", "marcar", ["CombatManager.EsJefe(objetivo)", "marcas[objetivo] ="], [],
     "la baliza solo se pega a un jefe impactado de verdad, y reemplaza la marca anterior"),
    ("Combate/ArqueroManager.luau", "modificadorMarca",
     ["m.Hasta", "EstaVivo(objetivo)", "m.Duenio.Parent", "GrupoManager.MismoGrupo", "EfectosCombate.MultiplicadorMarca", "MismaInstancia"], [],
     "el bono de la marca se revalida en cada golpe: vigencia, grupo e instancia"),
    ("Combate/ArqueroManager.luau", "puedeDisparar", ["bal.SoloJefes", "EsJefe", "DataManager.HasItem"], [],
     "la baliza se rechaza antes de cobrar si el objetivo no es un jefe"),
    # Arquero, hito F.1: Gran Bombardeo y Ráfaga de Mil Soles.
    ("Combate/ArqueroManager.luau", "lluvia",
     ["zona.MaxImpactos", "CombatManager.PuedeImpactar", "ALTURA_ZONA", "Workspace:Raycast", "zona.MaxObjetivos", "Balistica.MasCercanos"], [],
     "una oleada respeta el presupuesto de objetivos y revalida golpes, altura y línea de visión"),
    ("Combate/ArqueroManager.luau", "milSoles",
     ["CombatManager.EnemigosEnRadio", "alcanzados[e]", "CombatManager.PuedeImpactar", "ALTURA_ZONA", "Geometria.EnCono", "Workspace:Raycast", "alcanzados[e] = true", "ImpactoBalistico"], ["ProyectilesManager"],
     "el cono elige con instancia, altura y línea de visión, una vez por enemigo, y aplica por el motor"),
    ("Combate/CombatManager.luau", "ejecutar", ["hab.ResuelveEspecial", "table.clear(objetivos)"], [],
     "una habilidad que resuelve sus objetivos no recibe los del motor al lanzar"),
    # Arquero, hito F.2: Juicio Celestial y Ojo del Caza-Dioses.
    ("Combate/ArqueroManager.luau", "ejecutar",
     ["EstaVivo(objetivo)", "PuedeImpactar", "CombatManager.Jerarquia", "EfectosCombate.PuedeEjecutar", "CombatManager.DanioDirecto"], [":Destroy", "Health = 0", "BreakJoints"],
     "la ejecución revalida al impactar y mata por la tubería del motor (escudos, fases, muerte y botín una vez)"),
    ("Combate/ArqueroManager.luau", "cobrarYLanzar", ["Balistica.PotenciaAlLanzar", "adquirir(c, hab, apunte)", "opcionesFlecha"], [],
     "la potencia del Ojo se fija al lanzar cada disparo"),
    ("Combate/ArqueroManager.luau", "ojoCazaDioses", ["ojo[player] ="], ["OtorgarEstado", "Critico ="],
     "el Ojo no toca el crítico del personaje: solo marca hasta cuándo se potencian los disparos"),
    ("Combate/CombatManager.luau", "calcularDanio", ["potenciaImpacto", "potencia.Critico", "potencia.IgnorarArmadura", "mitigacion"], [],
     "la potencia fuerza el crítico de ese golpe y quita solo la mitigación por defensa"),
    ("Combate/CombatManager.luau", "CombatManager.ImpactoBalistico", ["potenciaImpacto = potencia", "aplicarEfecto", "potenciaImpacto = nil"], [],
     "la potencia vale solo durante ese impacto"),
    # Arquero, hito F.3: Dominio de la Distancia y Legado del Bosque Eterno.
    ("Combate/CombatManager.luau", "aplicarEfecto", ["EsHostil", "EfectosCombate.EsCuerpoACuerpo", "RangoCuerpoACuerpo", "rechazaCuerpoACuerpo(fuente, objetivo)"], [],
     "el campo solo rechaza habilidades cuerpo a cuerpo (no hechizos a distancia, flechas ni ambiente)"),
    ("Combate/CombatManager.luau", "CombatManager.AtaqueNpc", ["rechazaCuerpoACuerpo(npc, objetivo)", "aplicarDanio"], [],
     "el golpe cuerpo a cuerpo de un NPC contra un campo se rechaza"),
    ("Combate/ArqueroManager.luau", "rechazoDominio", ["dominioDe(objetivo)", "EfectosCombate.RechazaCuerpoACuerpo", "CombatManager.Jerarquia"], [],
     "el rechazo respeta radio y jefes"),
    ("Combate/ArqueroManager.luau", "repeler",
     ["dominioDe(c)", "EfectosCombate.EsJefe", "CombatManager.PuedeImpactar", "CombatManager.Desplazable", "Geometria.DestinosRetroceso", "Desplazamiento.LugarSeguro", "Desplazamiento.Mover"], [],
     "el campo empuja con destinos seguros, sin jefes, inmunes ni objetivos fuera de las reglas de PvP"),
    ("Combate/ArqueroManager.luau", "prevenirMuerte",
     ["CombatManager.DeJugador(player) ~= objetivo", "EfectosCombate.ResolverLegado", "MaxHealth", "destinoLegado", "Desplazamiento.Mover", "EntrarSigilo", "quitarLegado(player)"], ["task.wait", "task.delay", "LoadCharacter", "Health ="],
     "el Legado se consume una vez, no cede el hilo, mueve por el anti-cheat y devuelve la vida sin revivir"),
    ("Combate/ArqueroManager.luau", "adquirir", ["origenDe(c)", "CombatManager.AlcanceDe", "(pos - origen).Magnitude > alcance", "CombatManager.PuedeImpactar", "Workspace:Raycast"], [],
     "el Ojo solo fija enemigos al alcance y a la vista del arco (revisión del hito F)"),
    ("Combate/ArqueroManager.luau", "destinoLegado", ["Geometria.Anillos", "Workspace:Raycast", "Desplazamiento.LugarSeguro"], ["task.wait"],
     "el destino del Legado es de la misma sala (línea de visión) y seguro"),
    # Hito G: devolución de munición con respaldo al buzón, cupos de rendimiento.
    ("Combate/ArqueroManager.luau", "devolverMunicion", ["DataManager.AddItem", "Buzon.EnviarItem", "arquero:municion:"], [],
     "sin lugar o sin perfil, la munición devuelta va al buzón con un id fijo (no se pierde ni se duplica)"),
    ("Combate/ArqueroManager.luau", "devolver", ["CombatManager.Reembolsar", "Municion.Reembolsar", "devolverMunicion"], ["DataManager.AddItem"],
     "la devolución pasa por el libro (una vez) y por devolverMunicion"),
    ("Combate/ArqueroManager.luau", "cerrarRafaga", ["Municion.Cerrar", "devolverMunicion"], ["DataManager.AddItem"],
     "las flechas no disparadas de una ráfaga vuelven una vez, con respaldo al buzón"),
    ("Combate/ProyectilesManager.luau", "paso", ["balance.IntervaloRumbo", "Balistica.GastarCupo", "if enviar then"], [],
     "las trayectorias de flechas guiadas respetan el cupo de red del servidor"),
    ("Combate/ProyectilesManager.luau", "paso", ["Workspace:GetAttribute(ATRIBUTO_DIAGNOSTICO) == true", "if diagnostico then", "MedidorRendimiento.Frame"], [],
     "el diagnóstico de proyectiles es opcional y escribe una línea por ventana, no por frame"),
    ("Combate/ProyectilesManager.luau", "avanzar", ["Balistica.Subpasos(dt, balance.Subpaso, balance.MaxSubpasos)"], [],
     "subpasos por frame acotados"),
    # Revisión independiente del hito G.
    ("Combate/ArqueroManager.luau", "repeler", ["empujados += 1", "Geometria.DestinosRetroceso", "Desplazamiento.LugarSeguro"], [],
     "M1: el tope de empujes cuenta intentos, no éxitos"),
    ("Combate/CombatManager.luau", "CombatManager.AtaqueNpc", ["EfectosCombate.BarreraFrena(jerarquiaDe(npc))", "hayBarrera"], [],
     "M3: una barricada temporal no anula el cuerpo a cuerpo de un jefe"),
    ("Combate/ArqueroManager.luau", "devolverMunicion", ["HttpService:GenerateGUID"], [],
     "M4: el id del buzón es único entre servidores"),
    ("Combate/ArqueroManager.luau", "ArqueroManager.Init",
     ["terminarDominio(player)", "quitarMuros(player)", "instinto[player] = nil", "darKit(player)", "DataManager.AntesDeLiberar:Connect", "cerrarRafaga"], [],
     "M4/L2: la ráfaga devuelve al perfil antes de liberarlo; el Instinto no sigue en otra clase"),
    ("Combate/ArqueroManager.luau", "puedeVoltereta", ["CombatManager.Inmovil", "enZen(c)"], [],
     "L1: no se sale del Zen con la Voltereta"),
    ("Combate/ArqueroManager.luau", "puedeGancho", ["CombatManager.Inmovil", "enZen(c)"], [],
     "L1: no se sale del Zen con el gancho"),
    ("Combate/ArqueroManager.luau", "explotar", ["CombatManager.ImpactoBalistico(c, hab, e, 1, potencia)"], [],
     "L3: la explosión lleva la potencia del Ojo"),
    ("Combate/ArqueroManager.luau", "opcionesFlecha", ["explosion.Radio, p.Potencia"], [],
     "L3: la flecha de fuego pasa su potencia a la explosión"),
    ("Combate/ArqueroManager.luau", "lluvia", ["table.insert(elegibles, e)", "Balistica.MasCercanos(candidatos"], [],
     "L4: el presupuesto por oleada se aplica sobre los elegibles"),
    ("Combate/ProyectilesManager.luau", "ProyectilesManager.Init", ["vivos[i].Fuente.Player == player"], ["CombatManager.DeJugador"],
     "L5: la limpieza por desconexión no depende de un combatiente ya quitado"),
    ("Combate/ArqueroManager.luau", "prevenirMuerte", ["if not Desplazamiento.Mover"], [],
     "L6: un movimiento fallido del Legado queda registrado"),
    ("Combate/ArqueroManager.luau", "voltereta", ["destinoVoltereta", "Desplazamiento.Mover", "CombatManager.Reembolsar"], [],
     "una voltereta sin destino no se cobra (auditoría del hito G)"),
    ("Combate/ArqueroManager.luau", "lluvia", ["DataManager.RemoveItem", "ZonasCombate.Crear", "CombatManager.Reembolsar", "devolverMunicion"], ["DataManager.AddItem"],
     "si la zona no se crea, las flechas vuelven con respaldo al buzón (auditoría del hito G)"),
    ("Combate/ArqueroManager.luau", "repeler", ["BALANCE.Dominio.MaxEmpujes", "empujados += 1"], [],
     "el Dominio empuja como mucho MaxEmpujes por pulso"),
    ("Combate/ArqueroManager.luau", "destinoLegado", ["L.MaxIntentos"], [],
     "la búsqueda sincrónica del Legado está acotada"),
    ("Combate/CombatManager.luau", "CombatManager.ImpactoBalistico", ["CombatManager.PuedeImpactar", "aplicarEfecto"], [],
     "el impacto revalida hostilidad, visibilidad e instancia en el momento"),
    ("Combate/CombatManager.luau", "CombatManager.PuedeImpactar", ["vivo(objetivo)", "puedeAtacar", "EsInvisible", "MismaInstancia"], [],
     "a quién le puede pegar una flecha o una explosión: vivo, atacable, visible y en la instancia"),
    # Arquero, hito D.
    ("Combate/CombatManager.luau", "ejecutar", ["if hab.Balistica or hab.Zona or hab.ResuelveEspecial then", "table.clear(objetivos)", "for _, o in objetivos do"], [],
     "un disparo balístico o una zona no aplican efectos al lanzar, aunque tengan objetivo elegido"),
    ("Combate/ArqueroManager.luau", "lluvia",
     ["DataManager.RemoveItem", "CombatManager.RadioDe", "ZonasCombate.Crear", "zona.MaxImpactos", "CombatManager.PuedeImpactar", "ALTURA_ZONA", "Workspace:Raycast", "ImpactoBalistico", "EmitirVisual"], ["ProyectilesManager"],
     "la lluvia es una zona lógica con costo por activación, golpes por enemigo limitados y revalidación en cada pulso, sin proyectiles físicos"),
    ("Combate/ArqueroManager.luau", "centroLluvia", ["Balistica.Finito", "CombatManager.AlcanceDe", "Workspace:Raycast", "ZonasCombate.AlSuelo", "ALTURA_ZONA"], [],
     "la zona va dentro del alcance, del lado de acá de una pared y sobre suelo cercano"),
    ("Combate/ArqueroManager.luau", "rafagaSigue", ["CombatManager.Desarmado(c)"], [],
     "un desarme corta la ráfaga"),
    ("Combate/CombatManager.luau", "completarCasteo", ["CombatManager.Desarmado(c)", "BloqueadaPorDesarme", "MovimientoMaxCasteo"], [],
     "un desarme a mitad de casteo lo cancela"),
    ("Combate/ArqueroManager.luau", "encadenar", ["CombatManager.EnemigosEnRadio", "CombatManager.PuedeImpactar", "Workspace:Raycast", "Balistica.Cadena", "ImpactoBalistico"], [],
     "la cadena salta a vecinos atacables con línea de visión, sin repetir, por el motor"),
    ("Combate/ProyectilesManager.luau", "pared", ["p.Atravesar and pieza:GetAttribute", "pieza.CanCollide and not esCombatiente and not atravesable"], [],
     "solo se atraviesan piezas marcadas, y solo con una flecha que puede"),
    ("Combate/ProyectilesManager.luau", "avanzar", ["p.Guiado", "CombatManager.PuedeImpactar(p.Fuente, o)", "Balistica.Girar", "p.Guiado = nil", "Balistica.Paso"], [],
     "el guiado gira de a poco mientras el objetivo sea elegible y se pierde si deja de serlo"),
    ("Combate/CombatManager.luau", "aplicarEfecto", ["EfectosCombate.AdmiteElemento", "EfectosCombate.FactorElemental", "factor <= 0"], [],
     "el daño elemental pasa por la resistencia del objetivo, y la total lo vuelve inmune"),
    ("Combate/ArqueroManager.luau", "explotar", ["CombatManager.EnemigosEnRadio", "CombatManager.PuedeImpactar", "Workspace:Raycast", "ImpactoBalistico", "EmitirVisual"], [],
     "la explosión daña por el motor, con línea de visión, y el visual sale después de aplicar"),
    ("Combate/ArqueroManager.luau", "rafaga",
     ["DataManager.RemoveItem", "Municion.Anotar", "flechaHacia", "Municion.Usar", "rafagaSigue", "Municion.Usar", "cerrarRafaga"], [],
     "la ráfaga cobra una vez, marca cada flecha que sale, revalida antes de cada una y devuelve las no disparadas una vez"),
    ("Combate/ArqueroManager.luau", "rafagaSigue", ["r.Cancelada", "EstaVivo", "Silenciado", "CLASE", "r.Arma", "DeJugador(player) ~= c", "PuedeImpactar"], [],
     "muerte, desconexión, clase, arma, cancelación u objetivo perdido cortan la ráfaga"),
    ("Combate/ArqueroManager.luau", "lugarTrampa", ["Workspace:Raycast(c.Raiz.Position"], ["apunte"],
     "el lugar de la trampa lo elige el servidor bajo el Arquero, no el cliente"),
    ("Combate/ArqueroManager.luau", "puedeTrampa", ["TrampasManager.ActivasDe", "lugarTrampa"], ["RegistrarOculta"],
     "límite de trampas por dueño antes de cobrar"),
    ("Combate/ArqueroManager.luau", "destinoGancho", ["Balistica.Finito", "Workspace:Raycast", "CombatManager.Obtener", "Geometria.DestinoGancho", "Desplazamiento.LugarSeguro"], [],
     "el gancho necesita una superficie real al alcance, nunca techo ni personaje, y un lugar seguro para caer"),
    ("Combate/ArqueroManager.luau", "puedeGancho", ["Inmovil", "destinoGancho"], ["Mover("],
     "el gancho se rechaza antes de cobrar si no hay destino seguro"),
    ("Mecanismos/TrampasManager.luau", "TrampasManager.RegistrarOculta", ["Mecanismos.InstanciaDeTrampa", "MecanismosComun.InstanciaDe(player)", "MarcarDetectada(datos, player.UserId"], ["Instance.new", ".Parent ="],
     "la trampa oculta no tiene pieza, es de la instancia de su dueño y solo la ve él"),
    ("Mecanismos/TrampasManager.luau", "revisarOcultas", ["e.Hasta", "instanciaDuenio ~= d.Instancia", "EnemigosEnRadio", "PuedeImpactar", "Mecanismos.Disparar(d)", "alActivar"], [],
     "vence, se va si el dueño dejó la instancia y dispara una sola vez sobre un enemigo atacable"),
    ("Mecanismos/TrampasManager.luau", "alAlcance", ["Mecanismos.TrampaAlAlcance", "MecanismosComun.Autorizado"], [],
     "una trampa de mazmorra (de mazmorra o de jugador) solo existe para los de esa instancia"),
]


def revisar_contratos(archivos: dict[str, str], contratos=CONTRATOS) -> list[str]:
    fallas: list[str] = []
    for archivo, funcion, deben, prohibidos, por_que in contratos:
        texto = archivos.get(archivo)
        if texto is None:
            fallas.append(f"{archivo}: no existe ({por_que})")
            continue
        cuerpo = cuerpo_funcion(_limpiar_luau(texto), funcion)
        if cuerpo is None:
            fallas.append(f"{archivo}: no encontré {funcion} ({por_que})")
            continue
        # Frases con cadenas: el orden se busca con las cadenas vaciadas (como
        # el cuerpo) y, además, la frase literal tiene que estar en la función
        # sin comentarios. Así una frase como pedir("X", a) exige la "X" real.
        crudo: str | None = None
        desde = 0
        for frase in deben:
            normal = _vaciar_cadenas(frase)
            i = cuerpo.find(normal, desde)
            if i < 0:
                fallas.append(f"{archivo} · {funcion}: falta {frase!r} o está fuera de orden ({por_que})")
                break
            if normal != frase:
                if crudo is None:
                    crudo = cuerpo_funcion(_sin_comentarios(texto), funcion) or ""
                if frase not in crudo:
                    fallas.append(f"{archivo} · {funcion}: falta {frase!r} ({por_que})")
                    break
            desde = i + len(normal)
        for frase in prohibidos:
            if frase in cuerpo:
                fallas.append(f"{archivo} · {funcion}: no puede contener {frase!r} ({por_que})")
    return fallas


def regla_contratos() -> list[str]:
    # Un contrato sobre un archivo que no existe es una falla, no un salto
    # silencioso (antes se ignoraba: un contrato mal escrito no protegía nada).
    archivos = {}
    faltan: list[str] = []
    for archivo in sorted({c[0] for c in CONTRATOS}):
        ruta = SISTEMAS / archivo
        if ruta.exists():
            archivos[archivo] = ruta.read_text(encoding="utf-8")
        else:
            faltan.append(f"{archivo}: el contrato apunta a un archivo que no existe")
    return faltan + revisar_contratos(archivos)


def regla_acciones_gamepad() -> list[str]:
    """Regla 14: cada acción de clase del mando (ControlesGamepad) existe en el
    servidor, registrada para esa clase con AccionesClase.Registrar. Así el
    mando nunca manda una acción que el servidor no conoce."""
    import re
    fallas: list[str] = []
    texto = (RAIZ / "src/ReplicatedStorage/Configs/ControlesGamepad.luau").read_text(encoding="utf-8")
    bloque = texto[texto.index("ControlesGamepad.AccionesClase"):]
    bloque = bloque[: bloque.index("} :: ")]
    registradas: set[tuple[str, str]] = set()
    for archivo in (RAIZ / "src/ServerScriptService").rglob("*.luau"):
        for m in re.finditer(r'AccionesClase\.Registrar\(\s*"(\w+)"\s*,\s*"(\w+)"', archivo.read_text(encoding="utf-8")):
            registradas.add((m.group(1), m.group(2)))
    clase = None
    hay = 0
    for linea in bloque.splitlines():
        m = re.match(r"\s*(\w+)\s*=\s*\{\s*$", linea)
        if m:
            clase = m.group(1)
            continue
        for accion in re.findall(r'Accion\s*=\s*"(\w+)"', linea):
            hay += 1
            if (clase, accion) not in registradas:
                fallas.append(f"ControlesGamepad: {clase}.{accion} no está registrada en el servidor")
        # Una ranura de tipo Interfaz abre un panel del cliente: algún script
        # del cliente tiene que atenderlo (AlternarInterfazClase con ese nombre).
        for interfaz in re.findall(r'Interfaz\s*=\s*"(\w+)"', linea):
            hay += 1
            atendida = any(
                "AlternarInterfazClase" in f.read_text(encoding="utf-8") and f'"{interfaz}"' in f.read_text(encoding="utf-8")
                for f in (RAIZ / "src/StarterPlayer").rglob("*.luau")
                if f.name != "CombatClient.client.luau"
            )
            if not atendida:
                fallas.append(f"ControlesGamepad: {clase}.{interfaz} no la abre ninguna interfaz del cliente")
    if hay == 0:
        fallas.append("ControlesGamepad: no encontré ninguna acción (¿cambió el formato?)")
    # R1 es el modificador de las barras: solo CombatClient lo enlaza (el mapa
    # se abre con EventosCliente.AlternarMapa al soltarlo). Si otro script lo
    # enlazara, los dos procesarían la misma combinación.
    # Leer su estado (IsGamepadButtonDown) no es enlazarlo: lo hace el panel
    # del Summoner para saber si R1 + ↓ / → llegan con el panel abierto.
    for archivo in (RAIZ / "src/StarterPlayer").rglob("*.luau"):
        if archivo.name == "CombatClient.client.luau":
            continue
        for linea in archivo.read_text(encoding="utf-8").splitlines():
            if "KeyCode.ButtonR1" in linea and "IsGamepadButtonDown" not in linea:
                fallas.append(f"{archivo.name} enlaza ButtonR1: el modificador de las barras es de CombatClient")
                break
    return fallas


def regla_fuente_auras_summoner() -> list[str]:
    """Regla 16 (12/12): la política de auras del Summoner depende de un
    formato de texto. `fuenteDe` arma `Habilidad#UserId`; AcumulacionAuras
    reconoce el efecto por lo que está antes de `#`; `auraBuffer` aplica con
    esa fuente y la anota para que `Limpiar` la quite al irse la entidad.
    Si alguno cambia sin el otro, la regla del mayor deja de aplicarse (o
    las auras quedan pegadas) sin que ninguna prueba pura lo vea."""
    import re
    fallas: list[str] = []
    hab = (RAIZ / "src/ServerScriptService/Systems/Combate/SummonerHabilidades.luau").read_text(encoding="utf-8")
    acu = (RAIZ / "src/ReplicatedStorage/Modules/AcumulacionAuras.luau").read_text(encoding="utf-8")

    def cuerpo(texto: str, nombre: str) -> str:
        m = re.search(rf"local function {nombre}\b.*?\nend\n", texto, re.S)
        return m.group(0) if m else ""

    fuente = cuerpo(hab, "fuenteDe")
    if "`{hab.Id}#{" not in fuente:
        fallas.append("SummonerHabilidades.fuenteDe ya no arma `Habilidad#UserId`")
    aura = cuerpo(hab, "auraBuffer")
    for token in ("fuenteDe(c, hab)", "AplicarEfecto(c, o, efecto, fuente)", ".Auras[fuente] = true"):
        if token not in aura:
            fallas.append(f"SummonerHabilidades.auraBuffer: falta {token!r}")
    if '"^([^#]+)#"' not in acu:
        fallas.append("AcumulacionAuras ya no reconoce el efecto antes de `#`")
    return fallas


# Regla 23 (19/12): la facción neutral se llama Neutral (datos v6). "Violeta"
# solo puede quedar en el registro histórico de migraciones, cuyo paso v3→v4 la
# escribe y el v5→v6 la normaliza. En cualquier otro archivo de src/, código o
# comentario, es un resto del nombre viejo: una comparación contra "Violeta"
# nunca sería cierta con perfiles migrados, y un comentario así engaña.
VIOLETA = re.compile(r"\b[Vv]ioletas?\b")
ARCHIVO_HISTORICO_FACCION = "MigracionesDatos.luau"
# El color violeta de cosas que no son la facción (portales del minimapa).
VIOLETA_PERMITIDO = re.compile(r"portales \(violeta\)")


def revisar_sin_violeta(archivos: dict[str, str]) -> list[str]:
    fallas: list[str] = []
    for ruta, texto in archivos.items():
        if ruta.endswith(ARCHIVO_HISTORICO_FACCION):
            continue
        for n, linea in enumerate(texto.splitlines(), 1):
            if VIOLETA.search(linea) and not VIOLETA_PERMITIDO.search(linea):
                fallas.append(f"{ruta}:{n}: la facción neutral se llama Neutral desde la v6: {linea.strip()}")
    return fallas


def regla_sin_violeta() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    return revisar_sin_violeta(archivos)


# Regla 24 (19/12): el equipo de Roblox de un jugador lo deciden dos sistemas.
# FaccionesManager lo pone en el de su facción; la Guerra lo toma prestado con
# FaccionesManager.Reclamar y lo devuelve con Soltar. `.Team = nil` deja al
# jugador sin equipo (el bug R2 del plan de migración: salir de la Guerra te
# dejaba sin facción), y asignar `.Team` desde otro lado pisa a los dos.
ASIGNA_TEAM = re.compile(r"\.Team\s*=(?!=)\s*(\S+)")
DUENOS_TEAM = ("FaccionesManager.luau", "ArchitectWarManager.luau")


def revisar_equipos(archivos: dict[str, str]) -> list[str]:
    fallas: list[str] = []
    for ruta, texto in archivos.items():
        for n, linea in enumerate(texto.splitlines(), 1):
            m = ASIGNA_TEAM.search(linea.split("--", 1)[0])
            if not m:
                continue
            if m.group(1).startswith("nil"):
                fallas.append(f"{ruta}:{n}: `.Team = nil` deja al jugador sin facción; usá FaccionesManager.Soltar")
            elif not ruta.endswith(DUENOS_TEAM):
                fallas.append(f"{ruta}:{n}: solo FaccionesManager y la Guerra asignan Player.Team: {linea.strip()}")
    guerra = next((t for r, t in archivos.items() if r.endswith("ArchitectWarManager.luau")), None)
    if guerra is not None:
        cuerpo = cuerpo_funcion(guerra, "ponerEnEquipo") or ""
        if "FaccionesManager.Reclamar" not in cuerpo or cuerpo.find("FaccionesManager.Reclamar") > cuerpo.find(".Team ="):
            fallas.append("ArchitectWarManager.ponerEnEquipo tiene que llamar a FaccionesManager.Reclamar antes de asignar el equipo")
        if "FaccionesManager.Soltar" not in (cuerpo_funcion(guerra, "sacarDeEquipo") or ""):
            fallas.append("ArchitectWarManager.sacarDeEquipo tiene que devolver al jugador con FaccionesManager.Soltar")
    return fallas


def regla_equipos() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    return revisar_equipos(archivos)


# ----------------------------------------------------------------------
# Regla 25 (20/12): Geómetra.
# ----------------------------------------------------------------------
#
#   * Cada manejador GE_* del catálogo está registrado en GeometraManager.
#   * GeometraManager no carga personajes, no toca la vida a mano, no
#     persiste nada (nodos, figuras y campos son temporales) ni escribe el
#     perfil: solo lo lee.
#   * El banco del servidor tiene un caso por SkillId (GEOMETER_001..030).

MANEJADOR_GE_DECLARADO = re.compile(r'Handler\s*=\s*"(GE_[A-Za-z]+)"')
MANEJADOR_GE_REGISTRADO = re.compile(r'\bR\(\s*"(GE_[A-Za-z]+)"')
GEOMETRA_PROHIBIDO = (
    (re.compile(r"\bLoadCharacter(?:Async)?\b"), "no carga personajes (la resurrección es de Resurrecciones)"),
    (re.compile(r"Humanoid\.Health\s*=(?!=)|\.Health\s*=(?!=)"), "no fija la vida a mano (daño y curas por el motor)"),
    (re.compile(r":TakeDamage\("), "no hace daño por fuera del motor"),
    (re.compile(r"DataStore|SetAsync|UpdateAsync|GetAsync"), "no persiste nada: lo construido es temporal"),
    (re.compile(r"DataManager\.(?!GetData\b|DatosCambiados\b)\w+"), "solo lee el perfil (GetData / DatosCambiados)"),
)


def revisar_geometra(archivos: dict[str, str], banco: str) -> list[str]:
    fallas: list[str] = []
    config = next((t for r, t in archivos.items() if r.endswith("Configs/GeometraConfig.luau")), "")
    manager = next((t for r, t in archivos.items() if r.endswith("GeometraManager.luau")), "")
    if not config or not manager:
        return ["Geómetra: falta GeometraConfig o GeometraManager"]
    declarados = set(MANEJADOR_GE_DECLARADO.findall(config))
    if not declarados:
        fallas.append("GeometraConfig: no encontré ningún manejador GE_ (¿cambió el formato?)")
    for falta in sorted(declarados - set(MANEJADOR_GE_REGISTRADO.findall(manager))):
        fallas.append(f"GeometraConfig: el manejador {falta} no está registrado en GeometraManager")
    for n, linea in enumerate(manager.splitlines(), 1):
        codigo = linea.split("--", 1)[0]
        for patron, motivo in GEOMETRA_PROHIBIDO:
            if patron.search(codigo):
                fallas.append(f"GeometraManager:{n}: {motivo}")
    ids = sorted(set(re.findall(r'Id = "(GEOMETER_\d{3})"', config)))
    if len(ids) != 30:
        fallas.append(f"Geómetra: el catálogo tiene {len(ids)} habilidades (contrato: 30)")
    casos = set(re.findall(r'caso\("(\d{3}) ', banco))
    for sid in ids:
        if sid[-3:] not in casos:
            fallas.append(f"tests/geometra-servidor.spec.luau: {sid} sin caso propio en la matriz")
    return fallas


def regla_geometra() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    banco_ruta = RAIZ / "tests" / "geometra-servidor.spec.luau"
    banco = banco_ruta.read_text(encoding="utf-8") if banco_ruta.exists() else ""
    return revisar_geometra(archivos, banco)


# ----------------------------------------------------------------------
# Regla 26 (20/12): gestor universal de ventanas.
# ----------------------------------------------------------------------
#
#   * Los ids estables de ventana (`Id = "..."` en UIKit.Ventana y
#     VentanaManager.Registrar) son válidos y no se repiten entre scripts.
#   * VentanaManager guarda SOLO por el camino limitado (enviarPendientes) y el
#     restablecimiento: exactamente dos Invoke("GuardarVentana").
#   * DataManager.SetVentana escribe por ReglasVentanas.Escribir (validación).
#   * La pantalla de muerte, la ganzúa y el arrastre de tarjetas viven por
#     encima de la banda de ventanas (no las tapa una ventana enfocada).

ID_VENTANA = re.compile(r'(?:UIKit\.Ventana\([^\n]*\{[^}]*|VentanaManager\.Registrar\([^)]*?)\bId\s*=\s*"([^"]*)"', re.S)
ID_VALIDO = re.compile(r"^[A-Za-z0-9_]{1,32}$")
GUI_ORDEN = re.compile(r'UIKit\.Gui\("(MuerteUI|GanzuaUI|ArrastreTarjetasUI)",\s*(\d+)\)')
BANDA_TOPE = re.compile(r"Tope\s*=\s*(\d+)")


def revisar_ventanas(archivos: dict[str, str]) -> list[str]:
    fallas: list[str] = []
    vistos: dict[str, str] = {}
    for ruta, texto in sorted(archivos.items()):
        for m in ID_VENTANA.finditer(texto):
            vid = m.group(1)
            if not ID_VALIDO.match(vid):
                fallas.append(f"{ruta}: id de ventana inválido «{vid}»")
            elif vid in vistos and vistos[vid] != ruta:
                fallas.append(f"{ruta}: el id de ventana «{vid}» ya lo usa {vistos[vid]}")
            else:
                vistos[vid] = ruta
    gestor = next((t for r, t in archivos.items() if r.endswith("Modules/VentanaManager.luau")), "")
    if not gestor:
        return fallas + ["falta ReplicatedStorage/Modules/VentanaManager.luau"]
    codigo = "\n".join(l.split("--", 1)[0] for l in gestor.splitlines())
    invocaciones = codigo.count('Invoke("GuardarVentana"')
    if invocaciones != 2:
        fallas.append(f"VentanaManager: {invocaciones} Invoke(\"GuardarVentana\") (se esperan 2: el limitado y el restablecimiento)")
    dm = next((t for r, t in archivos.items() if r.endswith("Systems/DataManager.luau")), "")
    if "ReglasVentanas.Escribir(" not in dm:
        fallas.append("DataManager.SetVentana no valida con ReglasVentanas.Escribir")
    tope = BANDA_TOPE.search(gestor)
    if not tope:
        fallas.append("VentanaManager: no encontré la banda de DisplayOrder (Tope = N)")
    else:
        limite = int(tope.group(1))
        encontrados = set()
        for ruta, texto in archivos.items():
            for m in GUI_ORDEN.finditer(texto):
                encontrados.add(m.group(1))
                if int(m.group(2)) <= limite:
                    fallas.append(f"{ruta}: {m.group(1)} en DisplayOrder {m.group(2)}, dentro de la banda de ventanas (≤ {limite})")
        for falta in sorted({"MuerteUI", "GanzuaUI", "ArrastreTarjetasUI"} - encontrados):
            fallas.append(f"no encontré UIKit.Gui(\"{falta}\", N)")
    return fallas


def regla_ventanas() -> list[str]:
    archivos = {
        a.relative_to(RAIZ).as_posix(): a.read_text(encoding="utf-8") for a in (RAIZ / "src").rglob("*.luau")
    }
    return revisar_ventanas(archivos)


def main() -> int:
    reglas = (
        ("movimientos declaran su gracia", regla_movimientos),
        ("códigos de error clasificados", regla_codigos_de_error),
        ("un handler por remote", regla_un_handler_por_remote),
        ("registro de places coherente", regla_registro_de_places),
        ("etiquetas conocidas por el auditor", regla_etiquetas_en_el_auditor),
        ("rutas de require documentadas", regla_rutas_documentadas),
        ("identificadores documentados existen", regla_identificadores_documentados),
        ("cotizaciones completas", regla_cotizaciones_completas),
        ("almacenes conscientes de Studio", regla_almacenes_studio),
        ("mecánicas especiales registradas", regla_especiales_registrados),
        ("estado del Asesino coherente", regla_estado_asesino),
        ("estado del Arquero coherente", regla_estado_arquero),
        ("estado del Summoner coherente", regla_estado_summoner),
        ("estado del Bardo y Bufón coherente", regla_estado_bardo),
        ("sin posturas del Bardo", regla_sin_posturas),
        ("Bardo sin restricciones de composición", regla_composicion_bardo),
        ("Mago Elemental: elemento del perfil y manejadores registrados", regla_mago_elemental),
        ("Paladín: manejadores registrados, sin daño y Fe solo del servidor", regla_paladin),
        ("Reaparición: una sola autoridad para cargar personajes", regla_reaparicion),
        ("contratos de mecanismos y supremas", regla_contratos),
        ("acciones de clase del mando registradas", regla_acciones_gamepad),
        ("fuente de las auras del Summoner coherente", regla_fuente_auras_summoner),
        ("la facción neutral se llama Neutral", regla_sin_violeta),
        ("equipos de facción: un solo dueño de Player.Team", regla_equipos),
        ("Geómetra: manejadores registrados, sin persistencia ni vida a mano", regla_geometra),
        ("ventanas: ids únicos, guardado limitado y críticas sobre la banda", regla_ventanas),
    )
    total = 0
    for nombre, regla in reglas:
        fallas = regla()
        total += len(fallas)
        if fallas:
            print(f"✗ {nombre}")
            for f in fallas:
                print(f"    {f}")
        else:
            print(f"ok {nombre}")
    # Línea para máquinas: el verificador la lee junto con el código de salida.
    print(f"RESULTADO_ESTATICAS reglas={len(reglas)} fallas={total}")
    return 1 if total or not reglas else 0


if __name__ == "__main__":
    sys.exit(main())
