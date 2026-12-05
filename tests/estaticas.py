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


def main() -> int:
    reglas = (
        ("movimientos declaran su gracia", regla_movimientos),
        ("códigos de error clasificados", regla_codigos_de_error),
        ("un handler por remote", regla_un_handler_por_remote),
        ("registro de places coherente", regla_registro_de_places),
        ("etiquetas conocidas por el auditor", regla_etiquetas_en_el_auditor),
        ("rutas de require documentadas", regla_rutas_documentadas),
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
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
