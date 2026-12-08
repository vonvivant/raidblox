"""Genera sourcemap.json para luau-lsp sin necesitar Rojo.

Rojo es la fuente de verdad del árbol (`rojo sourcemap`), y `tools/verificar.sh`
lo usa cuando está disponible. Esto es el respaldo para cuando no lo está: deduce
el árbol de la forma de `src/`, que para este proyecto da el mismo resultado
porque `default.project.json` mapea carpetas una a una.

Si algún día el proyecto de Rojo deja de ser un mapeo directo de carpetas (nodos
con $className propio, archivos .rbxm, rutas cruzadas), este respaldo deja de ser
equivalente y hay que exigir Rojo.
"""
import json, os, sys
root = sys.argv[1]
def node(path, name, cls=None):
    if os.path.isdir(path):
        children = [node(os.path.join(path, c), c) for c in sorted(os.listdir(path)) if c.endswith('.luau') or os.path.isdir(os.path.join(path,c))]
        return {"name": name, "className": cls or "Folder", "children": children}
    base = name[:-5]
    c = "ModuleScript"
    if base.endswith(".server"): base, c = base[:-7], "Script"
    elif base.endswith(".client"): base, c = base[:-7], "LocalScript"
    return {"name": base, "className": c, "filePaths": [os.path.relpath(path, root)]}
src = os.path.join(root, "src")
tree = {"name": "RaidBlox", "className": "DataModel", "children": [
    node(os.path.join(src, "ReplicatedStorage"), "ReplicatedStorage", "ReplicatedStorage"),
    node(os.path.join(src, "ServerScriptService"), "ServerScriptService", "ServerScriptService"),
    node(os.path.join(src, "ReplicatedFirst"), "ReplicatedFirst", "ReplicatedFirst"),
    {"name": "StarterPlayer", "className": "StarterPlayer", "children": [
        node(os.path.join(src, "StarterPlayer", "StarterPlayerScripts"), "StarterPlayerScripts", "StarterPlayerScripts"),
        node(os.path.join(src, "StarterPlayer", "StarterCharacterScripts"), "StarterCharacterScripts", "StarterCharacterScripts")]},
]}
json.dump(tree, open(os.path.join(root, "sourcemap.json"), "w"), indent=1)
