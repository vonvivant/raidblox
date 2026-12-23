#!/usr/bin/env python3
"""Convierte la salida del auditor de Studio en docs/inventario-workspace.md.

Cierra el circuito del punto 7: el auditor corre en Studio, imprime el CSV entre
marcas, vos lo copiás a un archivo, y esto lo trae al repositorio.

    python3 tools/importar-inventario.py pegado.txt

El archivo puede ser el log entero de la consola: esto busca las marcas
===RAIDBLOX-INVENTARIO-INICIO=== y ===RAIDBLOX-INVENTARIO-FIN:N=== y descarta
todo lo de alrededor. Si la cuenta de filas no coincide con la N de la marca de
cierre, avisa: significa que la consola de Studio cortó la salida y hay que
copiarla de nuevo (o correr `.Inventario()` solo, que imprime menos).

No inventa nada: si un campo no vino, queda vacío.
"""
import os
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
INICIO = "===RAIDBLOX-INVENTARIO-INICIO==="
FIN = "===RAIDBLOX-INVENTARIO-FIN:"

COLUMNAS = [
    "Ruta", "Nombre", "Clase", "Categoria", "IdLogico", "Faccion",
    "Etiquetas", "Atributos", "Scripts", "Visual", "Problemas", "NombrePropuesto",
]

CABECERA = """# Inventario del Workspace

**Documento generado.** Lo produce el auditor que corre dentro de Roblox Studio y lo trae al repositorio
`python3 tools/importar-inventario.py`. No lo edites a mano: la próxima importación lo sobrescribe.

Esto es lo que **está colocado en el mundo**, con lo que le falta a cada objeto para que el software lo reconozca.
Es distinto de [inventario-contenido.md](inventario-contenido.md), que dice qué contenido **existe en las
configuraciones**. Uno es el mundo, el otro es el catálogo.

Las instrucciones para generarlo están en [auditoria-workspace.md](auditoria-workspace.md).
"""


def leer_bloque(texto: str) -> tuple[list[list[str]], int | None, list[str]]:
    avisos: list[str] = []
    if INICIO not in texto:
        avisos.append(f"no encontré la marca {INICIO}: ¿copiaste desde antes del inicio?")
        return [], None, avisos
    cuerpo = texto.split(INICIO, 1)[1]
    esperadas: int | None = None
    if FIN in cuerpo:
        cuerpo, cola = cuerpo.split(FIN, 1)
        numero = cola.split("=", 1)[0].strip()
        if numero.isdigit():
            esperadas = int(numero)
    else:
        avisos.append("no encontré la marca de cierre: la salida puede estar cortada")

    filas: list[list[str]] = []
    for linea in cuerpo.splitlines():
        linea = linea.strip()
        if not linea or linea.startswith("==="):
            continue
        campos = linea.split(";")
        if campos[: len(COLUMNAS)] == COLUMNAS:
            continue  # la línea de encabezado
        if len(campos) < len(COLUMNAS):
            campos += [""] * (len(COLUMNAS) - len(campos))
        elif len(campos) > len(COLUMNAS):
            # Un valor traía un `;` que el auditor debería haber limpiado.
            avisos.append(f"fila con columnas de más, la recorté: {linea[:80]}")
            campos = campos[: len(COLUMNAS)]
        filas.append(campos)
    return filas, esperadas, avisos


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    ruta = sys.argv[1]
    if not os.path.exists(ruta):
        print(f"no existe el archivo {ruta}")
        return 2
    with open(ruta, encoding="utf-8", errors="replace") as f:
        filas, esperadas, avisos = leer_bloque(f.read())

    if not filas:
        print("no encontré ninguna fila de inventario.")
        for a in avisos:
            print(f"  aviso: {a}")
        return 1

    if esperadas is not None and esperadas != len(filas):
        avisos.append(
            f"la marca de cierre dice {esperadas} objetos y leí {len(filas)}:"
            " la consola de Studio cortó la salida, conviene copiarla de nuevo"
        )

    por_categoria: dict[str, list[list[str]]] = {}
    for fila in filas:
        por_categoria.setdefault(fila[3] or "SIN_CATEGORIA", []).append(fila)

    con_problemas = [f for f in filas if f[10]]
    partes = [CABECERA, ""]
    partes.append(f"**{len(filas)} objetos con contrato**, {len(con_problemas)} con algo que corregir.")
    partes.append("")

    if avisos:
        partes.append("> **Avisos de la importación**")
        for a in avisos:
            partes.append(f"> - {a}")
        partes.append("")

    if con_problemas:
        partes.append("## Lo que hay que corregir")
        partes.append("")
        partes.append("| Objeto | Categoría | Problemas | Nombre propuesto |")
        partes.append("|---|---|---|---|")
        for f in sorted(con_problemas, key=lambda x: (x[3], x[0])):
            partes.append(f"| `{f[0]}` | {f[3]} | {f[10]} | `{f[11]}` |")
        partes.append("")
        partes.append("Los códigos están explicados en [auditoria-workspace.md](auditoria-workspace.md).")
        partes.append("")

    partes.append("## Todo lo colocado, por categoría")
    for categoria in sorted(por_categoria):
        entradas = por_categoria[categoria]
        partes.append("")
        partes.append(f"### {categoria} ({len(entradas)})")
        partes.append("")
        partes.append("| Ruta | Nombre | Clase | ID lógico | Facción | Etiquetas | Visual |")
        partes.append("|---|---|---|---|---|---|---|")
        for f in sorted(entradas, key=lambda x: x[0]):
            partes.append(
                f"| `{f[0]}` | `{f[1]}` | {f[2]} | {f[4] or '—'} | {f[5] or '—'} | {f[6]} | {f[9]} |"
            )

    destino = os.path.join(RAIZ, "docs", "inventario-workspace.md")
    with open(destino, "w", encoding="utf-8") as f:
        f.write("\n".join(partes) + "\n")

    print(f"docs/inventario-workspace.md actualizado: {len(filas)} objetos, "
          f"{len(con_problemas)} con problemas, {len(por_categoria)} categorías")
    for a in avisos:
        print(f"  aviso: {a}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
