#!/usr/bin/env python3
"""Regenera docs/inventario-contenido.md desde las configuraciones.

Es el inventario de todo lo que existe como contenido: enemigos, jefes, puestos
de aparición, nodos de recolección, zonas y portales, mazmorras, niveles de
parcela y puntos de exploración. Sale de las configs y no de una lista escrita a
mano, porque una lista escrita a mano envejece sin que nadie se entere y después
nadie le cree.

    python3 tests/inventario.py

Lo corre `tools/verificar.sh`, que falla si el documento quedó distinto de las
configs: así el inventario no puede desincronizarse del código sin que la
verificación lo diga.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import run  # noqa: E402

LUAU = r"""
local function fila(...)
	local partes = { "ROW" }
	for _, v in { ... } do
		table.insert(partes, tostring(v))
	end
	print(table.concat(partes, "|"))
end

local function pos(v)
	if typeof(v) ~= "Vector3" then
		return "—"
	end
	return `{math.round(v.X)}, {math.round(v.Y)}, {math.round(v.Z)}`
end

local function ordenado(tabla)
	local claves = {}
	for k in tabla do
		table.insert(claves, k)
	end
	table.sort(claves)
	return claves
end

-- Enemigos --------------------------------------------------------------
local Enem = cargar("ReplicatedStorage/Configs/EnemigosConfig")
for _, id in ordenado(Enem.Enemigos) do
	local e = Enem.Enemigos[id]
	fila("enemigo", id, e.Nombre, e.Nivel, e.Vida, e.Danio, e.Defensa, e.RadioAgro, e.RadioCorrea, e.Escala, if e.Pasivo then "sí" else "no")
end

-- Puestos de aparición de enemigos --------------------------------------
for i, s in Enem.Spawns do
	fila("spawn", i, s.Enemigo, s.Zona, pos(s.Posicion), s.Cantidad, s.Dispersion, s.Reaparicion)
end

-- Jefes de mundo --------------------------------------------------------
local Raid = cargar("ReplicatedStorage/Configs/RaidBloxConfig")
for _, id in ordenado(Raid.Jefes) do
	local j = Raid.Jefes[id]
	fila("jefe", id, j.Nombre, j.Nivel, j.SaludBase, j.DanioBase, j.Zona or "—", pos(j.Posicion), j.Reaparicion or "—")
end

-- Nodos de recolección --------------------------------------------------
local Prof = cargar("ReplicatedStorage/Configs/ProfesionesConfig")
for _, id in ordenado(Prof.Nodos) do
	local n = Prof.Nodos[id]
	fila("nodo", id, n.Nombre or id, n.Profesion, n.NivelRequerido or 1, n.Herramienta, n.ItemId, n.Cantidad or 1, n.Reaparicion or "—")
end

-- Estaciones de crafteo (los tipos que piden las recetas) ---------------
local estaciones = {}
for _, r in Prof.Recetas do
	if r.Estacion then
		estaciones[r.Estacion] = (estaciones[r.Estacion] or 0) + 1
	end
end
for _, tipo in ordenado(estaciones) do
	fila("estacion", tipo, estaciones[tipo])
end

-- Zonas y portales ------------------------------------------------------
local Zone = cargar("ReplicatedStorage/Configs/ZoneConfig")
for _, id in ordenado(Zone.Zonas) do
	local z = Zone.Zonas[id]
	fila("zona", id, z.Nombre, z.PlaceId, z.NivelMinimo, z.Territorio or "—")
end

-- Mazmorras -------------------------------------------------------------
local Maz = cargar("ReplicatedStorage/Configs/MazmorrasConfig")
for _, id in ordenado(Maz.Mazmorras) do
	local m = Maz.Mazmorras[id]
	local salas = m.Salas or {}
	local jefe = m.Jefe
	fila("mazmorra", id, m.Nombre, m.PlaceId, m.NivelMinimo or 1, #salas, if jefe then jefe.Nombre else "—", m.Intentos or "—")
end

-- Barrios de parcelas ---------------------------------------------------
local Parc = cargar("ReplicatedStorage/Configs/ParcelasConfig")
for _, b in Parc.Barrios do
	fila("parcela", b.Id, b.Nombre, b.Zona, pos(b.Origen), `{b.Filas}x{b.Columnas}`, b.Filas * b.Columnas, b.Lado, b.Calle, b.Precio)
end

-- Puntos de exploración (piedras y lugares) -----------------------------
local Expl = cargar("ReplicatedStorage/Configs/ExploracionConfig")
for _, id in ordenado(Expl.Piedras) do
	local p = Expl.Piedras[id]
	fila("exploracion", "Piedra de teleport", id, p.Nombre, p.Zona, pos(p.Posicion), "—")
end
for _, id in ordenado(Expl.Interes) do
	local p = Expl.Interes[id]
	fila("exploracion", "Punto de interés", id, p.Nombre, p.Zona, pos(p.Posicion), p.Icono or "—")
end
"""

CABECERA = """# Inventario de contenido

**Documento generado. No lo edites a mano:** lo regenera `python3 tests/inventario.py` desde las configuraciones, y
`tools/verificar.sh` falla si quedó viejo. Para cambiar algo de acá, cambiá la config correspondiente.

Esto es qué existe en el juego como contenido y con qué números. Para saber **qué tenés que poner en Studio y cómo
etiquetarlo**, el documento es [contratos-visuales.md](contratos-visuales.md). Para los NPC, la lista completa con
su estado está en [npcs-matriz.md](npcs-matriz.md).

Una advertencia que vale para casi todo lo que sigue: **las posiciones viven en las configs, no en el Workspace.**
Los puestos de aparición de enemigos, los jefes y los puntos de exploración tienen su `Vector3` escrito en un
archivo de configuración. Eso choca con la división de responsabilidades —el posicionamiento es tuyo— y está
anotado como decisión pendiente en [contratos-visuales.md](contratos-visuales.md#posiciones-en-config-vs-en-el-mundo).
"""

SECCIONES = [
    ("enemigo", "## Enemigos\n\nHoy todos los modelos son procedurales (`crearModelo` en `EnemyManager`): una figura simple con la escala y el color de la config. Reemplazarlos por modelos tuyos es trabajo de diseño pendiente.\n",
     "| ID | Nombre | Nivel | Vida | Daño | Defensa | Radio agro | Radio correa | Escala | Pasivo |"),
    ("spawn", "## Puestos de aparición de enemigos\n\nCada puesto crea `Cantidad` enemigos repartidos en un círculo de radio `Dispersión` alrededor de la posición, y los repone `Reaparición` segundos después de morir.\n",
     "| # | Enemigo | Zona | Posición (x, y, z) | Cantidad | Dispersión | Reaparición (s) |"),
    ("jefe", "## Jefes de mundo (RaidBlox)\n", "| ID | Nombre | Nivel | Vida | Daño | Zona | Posición | Reaparición |"),
    ("nodo", "## Nodos de recolección\n\nCada nodo es una `BasePart` que vos colocás, con la etiqueta `NodoRecoleccion` y el atributo `Nodo` igual al ID de esta tabla.\n",
     "| ID del nodo | Nombre | Profesión | Nivel | Herramienta | Da | Cantidad | Reaparición |"),
    ("estacion", "## Estaciones de crafteo\n\nCada estación es una `BasePart` con la etiqueta `EstacionCrafteo` y el atributo `Estacion` igual al tipo de esta tabla.\n",
     "| Tipo (atributo `Estacion`) | Recetas que la usan |"),
    ("zona", "## Zonas\n\n`PlaceId = 0` significa **place no creado**. Ver [registro-places.md](registro-places.md).\n",
     "| ID | Nombre | PlaceId | Nivel mínimo | Territorio |"),
    ("mazmorra", "## Mazmorras\n", "| ID | Nombre | PlaceId | Nivel mínimo | Salas | Jefe final | Intentos |"),
    ("parcela", "## Barrios de parcelas\n\nCada barrio es una grilla de parcelas que el servidor arma desde `Origen`. Las parcelas no son objetos que coloques: las dibuja `ParcelaManager`.\n",
     "| ID | Nombre | Zona | Origen | Grilla | Parcelas | Lado (studs) | Calle | Precio |"),
    ("exploracion", "## Puntos de exploración\n\nLas piedras llevan la etiqueta `PiedraTeleport`; los lugares de interés, `PuntoInteres`. Si no colocás la parte, el sistema crea una procedural en la posición de la config.\n",
     "| Tipo | ID | Nombre | Zona | Posición | Icono |"),
]


def main():
    salida = run.ejecutar(run.base() + [LUAU], capturar=True)
    if salida.returncode != 0:
        sys.exit(salida.stderr or salida.stdout)
    filas = [l.split("|")[1:] for l in salida.stdout.splitlines() if l.startswith("ROW|")]
    por_tipo: dict[str, list[list[str]]] = {}
    for f in filas:
        por_tipo.setdefault(f[0], []).append(f[1:])

    partes = [CABECERA]
    for tipo, titulo, encabezado in SECCIONES:
        datos = por_tipo.get(tipo, [])
        partes.append("")
        partes.append(titulo.rstrip())
        partes.append("")
        if not datos:
            partes.append("_Ninguno declarado hoy._")
            continue
        partes.append(encabezado)
        partes.append("|" + "---|" * (encabezado.count("|") - 1))
        for d in datos:
            partes.append("| " + " | ".join(d) + " |")

    total = sum(len(v) for v in por_tipo.values())
    partes.append("")
    partes.append(f"---\n\n**{total} entradas** en {len(por_tipo)} categorías.")
    ruta = os.path.join(run.RAIZ, "docs", "inventario-contenido.md")
    with open(ruta, "w", encoding="utf-8") as f:
        f.write("\n".join(partes) + "\n")
    print(f"docs/inventario-contenido.md actualizado: {total} entradas, "
          + ", ".join(f"{k} {len(v)}" for k, v in sorted(por_tipo.items())))


if __name__ == "__main__":
    main()
