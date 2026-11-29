#!/usr/bin/env python3
"""Nadie mueve a un jugador sin avisarle al anti-cheat.

Mover el personaje a mano (`raiz.CFrame = ...` o `PivotTo`) sin pedir gracia
hace que el chequeo de velocidad lea el salto como imposible, **devuelva al
jugador al punto de partida** y encima le anote una infracción. Así se
reportaron las piedras teleport: "te hace viajar pero volvés a la piedra donde
warpeaste". Lo mismo les pasaba a dos de los tres pergaminos, al empujón del
recinto de un castillo y al "Ir" de depuración, sin que nadie lo hubiera
notado todavía.

Esta revisión no mira si el movimiento es correcto, solo que el archivo que
mueve a alguien sepa que el anti-cheat existe: la forma recomendada es
`AntiCheat.Mover`, que pide la gracia en el mismo paso.

Corre con: python3 tests/movimientos.py
"""

import pathlib
import re
import sys

RAIZ = pathlib.Path(__file__).resolve().parent.parent / "src" / "ServerScriptService"

# Formas de mover a un personaje que se usan en el repo.
PATRON = re.compile(r"(raiz\.CFrame\s*=|personaje:PivotTo|Modelo:PivotTo|\.Character[^\n]*PivotTo)")

# El anti-cheat es el que implementa la corrección: se exceptúa a sí mismo.
EXCEPCIONES = {"AntiCheat.luau"}


def main() -> int:
    malos = []
    for archivo in sorted(RAIZ.rglob("*.luau")):
        if archivo.name in EXCEPCIONES:
            continue
        texto = archivo.read_text(encoding="utf-8")
        if not PATRON.search(texto):
            continue
        if "AntiCheat.Mover" in texto or "AntiCheat.Gracia" in texto:
            continue
        malos.append(archivo.relative_to(RAIZ.parent.parent))

    if malos:
        print("Mueven un personaje sin avisarle al anti-cheat:")
        for m in malos:
            print(f"  - {m}")
        print("\nUsá AntiCheat.Mover(player, cframe), que pide la gracia en el mismo paso.")
        return 1

    print("ok: todo movimiento de personaje declara su gracia")
    return 0


if __name__ == "__main__":
    sys.exit(main())
