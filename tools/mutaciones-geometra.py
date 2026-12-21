#!/usr/bin/env python3
"""Campaña de mutaciones del Geómetra (20/12).

Rompe a propósito, de a una, las invariantes clave (polígono degenerado, nodo
ajeno, instancia, doble consumo, límites, arma, solicitud repetida, cobro y
costo de la construcción rápida, segunda resurrección, reembolso, recarga
exacta), corre `tests/run.py` y exige que alguna prueba falle. Siempre
restaura el archivo. Uso: python3 tools/mutaciones-geometra.py

«reembolso doble» es un mutante equivalente conocido: la guarda `devuelto`
de la Ascensión es defensa en profundidad; ningún orden de AlTerminar del
coordinador llega a reembolsar dos veces sin ella (docs/geometra.md).
"""
import subprocess, pathlib, sys
R = pathlib.Path(__file__).resolve().parent.parent
EQUIVALENTES = {"reembolso doble"}
PG = "src/ServerScriptService/Systems/Combate/PlanoGeometra.luau"
GM = "src/ServerScriptService/Systems/Combate/GeometraManager.luau"
RG = "src/ReplicatedStorage/Modules/ReglasGeometria.luau"
GC = "src/ReplicatedStorage/Configs/GeometraConfig.luau"
M = [
 ("polígono degenerado (sin área mínima)", RG, "\tif area < tol.AreaMin then", "\tif false then"),
 ("nodo ajeno", PG, "\tif a.OwnerUserId ~= p.OwnerUserId or b.OwnerUserId ~= p.OwnerUserId then", "\tif false then"),
 ("otra instancia", PG, "\tif a.InstanceId ~= p.InstanceId or b.InstanceId ~= p.InstanceId then", "\tif false then"),
 ("doble consumo", PG, '\tif not PlanoGeometra.Vigente(p, shapeId, generacion) then\n\t\treturn false\n\tend\n\tlocal f = p.Figuras[shapeId] :: Figura\n\tif not cambiarFigura(f, "Consumida") then\n\t\treturn false\n\tend', '\tlocal f = p.Figuras[shapeId] :: Figura\n\tif not f then return false end\n\tf.Estado = "Consumida"'),
 ("consumir sin resucitar a nadie", GM, '\t\tdevolverTodo("No se pudo resucitar a nadie.")\n\t\tsincronizar(player)\n\t\treturn\n', '\t\tdevolverTodo("No se pudo resucitar a nadie.")\n\t\tsincronizar(player)\n'),
 ("nodos infinitos", PG, "\tif vivos >= lim.Nodos then", "\tif false then"),
 ("validación del arma", RG, "\tif rota or tipoArma == nil then\n\t\treturn nil\n\tend", "\tif rota or tipoArma == nil or tipoArma == \"Arco\" then\n\t\treturn \"PHYSICAL\"\n\tend"),
 ("solicitud repetida", GM, "\tif vistas[id] then", "\tif false then"),
 ("maná de la rápida (no se exige el cobro)", GM, "\tif not ok then\n\t\tavisar(player, porque or \"No se puede construir ahora.\")", "\tif false then\n\t\tavisar(player, porque or \"No se puede construir ahora.\")"),
 ("costo de la rápida", GM, "{ Id = GeometraConfig.Conexion, Veces = n },", "{ Id = GeometraConfig.Conexion, Veces = n - 1 },"),
 ("segunda resurrección (reserva ignorada)", GM, "\t\tif token then", "\t\ttoken = token or \"forzado\"\n\t\tif token then"),
 ("reembolso doble", GM, "\t\tif devuelto then\n\t\t\treturn\n\t\tend", "\t\tif false then\n\t\t\treturn\n\t\tend"),
 ("simetría ajena borrada (al morir un Geómetra)", GM, "\t\t\tif simetrias[x] == s then\n\t\t\t\tsimetrias[x] = nil\n\t\t\tend", "\t\t\tsimetrias[x] = nil"),
 ("simetría sin tope (absorbe todo)", GM, "\tlocal usado = math.min(r.Restante, cantidad)", "\tlocal usado = cantidad"),
 ("recarga no exacta", GC, "RecargaExacta = if cat >= 2 then true else nil,", "RecargaExacta = nil,"),
]
ok = True
for nombre, ruta, a, b in M:
    f = R / ruta
    orig = f.read_text(encoding="utf-8")
    if orig.count(a) != 1:
        print(f"?? {nombre}: patrón no único ({orig.count(a)})"); ok = False; continue
    f.write_text(orig.replace(a, b), encoding="utf-8")
    try:
        r = subprocess.run(["python3", "tests/run.py"], cwd=R, capture_output=True, text=True)
        ult = [l for l in r.stdout.splitlines() if l.startswith("RESULTADO_PRUEBAS")]
        fallas = [l for l in r.stdout.splitlines() if l.startswith("FALLA")]
        print(f"{'MATADA ' if fallas else ('EQUIV. ' if nombre in EQUIVALENTES else 'VIVA   ')} {nombre}: {len(fallas)} fallas" + (f" (p. ej. {fallas[0][7:90]})" if fallas else ""))
        ok = ok and (bool(fallas) or nombre in EQUIVALENTES)
    finally:
        f.write_text(orig, encoding="utf-8")
sys.exit(0 if ok else 1)
