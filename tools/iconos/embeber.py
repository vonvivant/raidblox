#!/usr/bin/env python3
"""Mete los íconos (assets/iconos-profeta/<ID>.png, 64x64) en módulos Luau para
que el cliente los arme con EditableImage, sin subir imágenes a Roblox.
Formato de cada ícono (base64): 1 byte n-1 de colores, n*4 bytes de paleta
RGBA y 4096 índices (una paleta de 256 colores con difuminado)."""
import base64, os, sys
from PIL import Image

ORIGEN = "../../assets/iconos-profeta"
DESTINO = "../../src/ReplicatedStorage/Modules/IconosDatos"
POR_MODULO = 16

ids = sorted(f[:-4] for f in os.listdir(ORIGEN) if f.startswith("PROFETA_") and f.endswith(".png"))
datos = {}
for id in ids:
    im = Image.open(os.path.join(ORIGEN, id + ".png")).convert("RGBA")
    assert im.size == (64, 64), id
    q = im.quantize(colors=255, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG)
    pal = q.getpalette(rawmode="RGBA")
    idx = q.tobytes()
    n = max(idx) + 1
    cuerpo = bytes([n - 1]) + bytes(pal[: n * 4]) + idx
    datos[id] = base64.b64encode(cuerpo).decode()

os.makedirs(DESTINO, exist_ok=True)
for f in os.listdir(DESTINO):
    os.remove(os.path.join(DESTINO, f))
partes = [ids[i:i + POR_MODULO] for i in range(0, len(ids), POR_MODULO)]
for k, grupo in enumerate(partes, 1):
    with open(os.path.join(DESTINO, f"Parte{k}.luau"), "w") as fh:
        fh.write("--!strict\n-- Generado por tools/iconos/embeber.py: no editar a mano.\n")
        fh.write("local datos: { [string]: string } = {\n")
        for id in grupo:
            fh.write(f'\t{id} = "{datos[id]}",\n')
        fh.write("}\nreturn datos\n")
with open(os.path.join(DESTINO, "init.luau"), "w") as fh:
    fh.write("--!strict\n-- Íconos del Profeta en píxeles (generado por tools/iconos/embeber.py).\n")
    fh.write("-- Cada valor: base64 de [n-1][paleta RGBA n*4][4096 índices], 64x64.\n")
    fh.write("local partes: { { [string]: string } } = {\n")
    for k in range(1, len(partes) + 1):
        fh.write(f"\trequire(script.Parte{k}) :: {{ [string]: string }},\n")
    fh.write("}\nlocal datos: { [string]: string } = {}\nfor _, parte in partes do\n\tfor id, v in parte do\n\t\tdatos[id] = v\n\tend\nend\nreturn datos\n")
print(len(ids), "íconos en", len(partes), "módulos;", sum(len(v) for v in datos.values()) // 1024, "KB")
