#!/usr/bin/env python3
"""Corre las pruebas de datos fuera de Roblox, con el intérprete `luau`.

Arma un solo archivo con los módulos de configuración (son datos puros) y un
entorno mínimo que imita lo que usan de Roblox (script.Parent, game:GetService,
Color3, Vector3, Enum), y después ejecuta tests/*.spec.luau.

    python3 tests/run.py            # usa `luau` del PATH o ~/tools/luau

Estas pruebas revisan coherencia de datos y lógica pura. No reemplazan las
pruebas dentro de Roblox Studio (red, DataStore, física, interfaz).
"""
import os
import shutil
import subprocess
import sys
import tempfile

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(RAIZ, "src")
# Modules entra para poder probar los módulos de lógica pura que viven ahí
# (ValidadorModelo, por ejemplo). Los módulos se envuelven en una función y solo
# se ejecutan cuando una prueba los requiere, así que incluir los que tocan
# servicios de Roblox no cuesta nada mientras nadie los pida.
# Systems/Pruebas: herramientas de Studio con lógica pura (SimuladorCargas).
CARPETAS = [
    "ReplicatedStorage/Configs",
    "ReplicatedStorage/Shared",
    "ReplicatedStorage/Modules",
    "ServerScriptService/Systems/Pruebas",
]
# Módulos de servidor sueltos que una prueba ejecuta con dobles de sus
# dependencias (tests/paladin-servidor.spec.luau). Se envuelven igual que los
# demás: solo corren si una prueba los requiere.
ARCHIVOS_SERVIDOR = [
    "ServerScriptService/Systems/Combate/PaladinManager",
    "ServerScriptService/Systems/Combate/HealerManager",
    "ServerScriptService/Systems/BandoManager",
    "ServerScriptService/Systems/MigracionesDatos",
    "ServerScriptService/Systems/FaccionesManager",
    "ServerScriptService/Systems/Combate/PlanoGeometra",
    "ServerScriptService/Systems/Combate/GeometraManager",
    "ServerScriptService/Systems/Combate/ChamanManager",
]

PRELUDIO = r"""
local MODULOS = {}
local CACHE = {}

local Nodo = {}
local function nodo(ruta)
	return setmetatable({ __ruta = ruta }, Nodo)
end
Nodo.__index = function(self, clave)
	local ruta = rawget(self, "__ruta")
	if clave == "Parent" then
		return nodo((string.gsub(ruta, "/[^/]+$", "")))
	elseif clave == "Name" then
		return string.match(ruta, "[^/]+$")
	end
	return nodo(ruta .. "/" .. clave)
end

-- Una prueba puede poner un doble de un servicio (SERVICIOS.Players, ...)
-- mientras dura; sin doble, el nodo de siempre.
local SERVICIOS = {}
-- Globales de Roblox que no existen en el intérprete: sin un doble puesto por
-- la prueba (DOBLES.task, DOBLES.Instance, DOBLES.RaycastParams,
-- DOBLES.OverlapParams) fallan igual
-- que antes (no existen); con el doble, delegan en él.
local DOBLES = {}
local function globalDoble(nombre)
	return setmetatable({}, {
		__index = function(_, clave)
			local d = DOBLES[nombre]
			if d == nil then
				error(nombre .. " no existe en las pruebas puras", 2)
			end
			return d[clave]
		end,
	})
end
local task = globalDoble("task")
local Instance = globalDoble("Instance")
local RaycastParams = globalDoble("RaycastParams")
local OverlapParams = globalDoble("OverlapParams")
local game = { GetService = function(_, nombre) return SERVICIOS[nombre] or nodo(nombre) end }

local function requerir(destino)
	local ruta = rawget(destino, "__ruta")
	if CACHE[ruta] == nil then
		local modulo = MODULOS[ruta]
		assert(modulo, "módulo no incluido en las pruebas: " .. ruta)
		CACHE[ruta] = modulo(nodo(ruta), requerir, game)
	end
	return CACHE[ruta]
end

local Color3 = {
	fromRGB = function(r, g, b) return { R = r / 255, G = g / 255, B = b / 255 } end,
	new = function(r, g, b) return { R = r or 0, G = g or 0, B = b or 0 } end,
	fromHex = function() return { R = 0, G = 0, B = 0 } end,
}
-- BrickColor: los configs de la Guerra de Arquitectos pintan los equipos con
-- BrickColor.new("Bright blue"). Para las pruebas basta con guardar el nombre.
local BrickColor = {
	new = function(nombre) return { Name = nombre, Color = { R = 0, G = 0, B = 0 } } end,
}

local Random = {}
Random.__index = Random
function Random.new(semilla)
	return setmetatable({ estado = (semilla or 0) % 2147483647 + 1 }, Random)
end
function Random.NextNumber(self, minimo, maximo)
	-- Generador congruencial simple: alcanza para probar rangos.
	self.estado = (self.estado * 48271) % 2147483647
	local u = self.estado / 2147483647
	if minimo == nil then
		return u
	end
	return minimo + u * (maximo - minimo)
end
function Random.NextInteger(self, minimo, maximo)
	return math.floor(self:NextNumber(minimo, maximo + 1 - 1e-9))
end

local Vector3 = {}
local MetaVector3 = {}
-- Magnitude y Unit son PROPIEDADES en Roblox, no métodos: `v.Magnitude`, no
-- `v:Magnitude()`. El stub viejo las tenía como funciones, así que `v.Magnitude`
-- devolvía una función y cualquier comparación fallaba. No se notaba porque
-- ningún módulo probado las usaba hasta Geometria (07/12).
MetaVector3.__index = function(v, clave)
	if clave == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif clave == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		if m == 0 then
			return Vector3.new(0, 0, 0)
		end
		return Vector3.new(v.X / m, v.Y / m, v.Z / m)
	end
	return MetaVector3[clave]
end
function Vector3.new(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, MetaVector3)
end
function MetaVector3.__add(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
function MetaVector3.__sub(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
function MetaVector3.__mul(a, k)
	if type(a) == "number" then
		a, k = k, a
	end
	return Vector3.new(a.X * k, a.Y * k, a.Z * k)
end
function MetaVector3.__eq(a, b)
	return a.X == b.X and a.Y == b.Y and a.Z == b.Z
end
function MetaVector3.__tostring(v)
	return string.format("%s, %s, %s", tostring(v.X), tostring(v.Y), tostring(v.Z))
end
function MetaVector3.Dot(a, b)
	return a.X * b.X + a.Y * b.Y + a.Z * b.Z
end
function MetaVector3.Cross(a, b)
	return Vector3.new(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X)
end
function MetaVector3.__unm(a)
	return Vector3.new(-a.X, -a.Y, -a.Z)
end
function MetaVector3.__div(a, k)
	return Vector3.new(a.X / k, a.Y / k, a.Z / k)
end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.one = Vector3.new(1, 1, 1)
local Vector2 = { new = function(x, y) return { X = x or 0, Y = y or 0 } end }
local UDim2 = {
	new = function(...) return { ... } end,
	fromScale = function(...) return { ... } end,
	fromOffset = function(...) return { ... } end,
}
-- Un CFrame de mentira: guarda sus argumentos y se puede multiplicar (el
-- resultado es el de la izquierda; nadie lo mide en las pruebas puras).
local MetaCFrame = { __mul = function(a) return a end }
local function cfDoble(...) return setmetatable({ ... }, MetaCFrame) end
local CFrame = {
	new = function(p, ...)
		local cf = cfDoble(p, ...)
		if getmetatable(p) == MetaVector3 then
			cf.Position, cf.LookVector = p, Vector3.new(0, 0, -1)
		end
		return cf
	end,
	Angles = cfDoble,
	fromMatrix = cfDoble,
	lookAt = function(desde, hacia)
		local cf = cfDoble(desde, hacia)
		cf.Position = desde
		local d = hacia - desde
		cf.LookVector = if d.Magnitude > 1e-9 then d.Unit else Vector3.new(0, 0, -1)
		return cf
	end,
}
local EnumProxy = {}
-- Memoriza: un Enum real devuelve SIEMPRE el mismo objeto, así que
-- `Enum.HumanoidRigType.R15 == Enum.HumanoidRigType.R15` tiene que ser true.
-- Sin esto, cualquier comparación contra un Enum da false y una prueba que
-- dependa de eso pasa o falla por el motivo equivocado.
EnumProxy.__index = function(self, clave)
	local hijos = rawget(self, "__hijos")
	if not hijos then
		hijos = {}
		rawset(self, "__hijos", hijos)
	end
	if hijos[clave] == nil then
		hijos[clave] = setmetatable({
			__nombre = rawget(self, "__nombre") .. "." .. clave,
			Name = clave,
		}, EnumProxy)
	end
	return hijos[clave]
end
local Enum = setmetatable({ __nombre = "Enum" }, EnumProxy)
local typeof = function(v)
	local t = type(v)
	if t == "table" and getmetatable(v) == Nodo then return "Instance" end
	-- Como en Roblox: un Vector3 es "Vector3", no "table" (ReglasGeometria
	-- rechaza todo punto que no lo sea, 20/12).
	if t == "table" and getmetatable(v) == MetaVector3 then return "Vector3" end
	return t
end
"""

ENVOLTORIO_INICIO = (
    'MODULOS["{ruta}"] = function(script, require, game)\n'
)


def luau():
    for candidato in ("luau", os.path.expanduser("~/tools/luau")):
        camino = shutil.which(candidato) or (candidato if os.path.exists(candidato) else None)
        if camino:
            return camino
    sys.exit("No encontré el intérprete `luau` (https://github.com/luau-lang/luau/releases).")


def base():
    """Preludio + módulos de configuración + la función cargar()."""
    partes = [PRELUDIO]
    for carpeta in CARPETAS:
        base = os.path.join(SRC, carpeta)
        for nombre in sorted(os.listdir(base)):
            if not nombre.endswith(".luau"):
                continue
            ruta = f"{carpeta}/{nombre[:-5]}"
            with open(os.path.join(base, nombre), encoding="utf-8") as f:
                fuente = f.read()
            partes.append(ENVOLTORIO_INICIO.format(ruta=ruta) + fuente + "\nend\n")
    for ruta in ARCHIVOS_SERVIDOR:
        with open(os.path.join(SRC, ruta + ".luau"), encoding="utf-8") as f:
            fuente = f.read()
        partes.append(ENVOLTORIO_INICIO.format(ruta=ruta) + fuente + "\nend\n")
    partes.append("local function cargar(ruta) return requerir(nodo(ruta)) end\n")
    return partes


def ejecutar(partes, capturar=False):
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf-8") as tmp:
        tmp.write("".join(partes))
    try:
        return subprocess.run([luau(), tmp.name], capture_output=capturar, text=True)
    finally:
        os.unlink(tmp.name)


def main():
    partes = base()
    # Cada archivo de pruebas corre en su propia función protegida: un error de
    # carga (fuera de `prueba`) cuenta como falla de ese archivo y no corta los
    # demás. Un archivo que no registra ninguna prueba también es una falla:
    # una prueba que no se ejecuta nunca puede figurar como aprobada.
    partes.append(
        "local PRUEBAS, FALLAS = 0, {}\n"
        "local ARCHIVOS, VACIOS = 0, {}\n"
        "local function prueba(nombre, fn)\n"
        "\tPRUEBAS += 1\n"
        "\tlocal ok, err = pcall(fn)\n"
        "\tif not ok then table.insert(FALLAS, nombre .. ': ' .. tostring(err)) end\n"
        "end\n"
        "local function exigir(condicion, mensaje)\n"
        "\tif not condicion then error(mensaje, 2) end\n"
        "end\n"
        "local function archivo(nombre, fn)\n"
        "\tARCHIVOS += 1\n"
        "\tlocal antes = PRUEBAS\n"
        "\tlocal ok, err = pcall(fn)\n"
        "\tif not ok then table.insert(FALLAS, 'carga de ' .. nombre .. ': ' .. tostring(err)) end\n"
        "\tif PRUEBAS == antes then table.insert(VACIOS, nombre) end\n"
        "end\n"
    )
    carpeta_pruebas = os.path.join(RAIZ, "tests")
    for nombre in sorted(os.listdir(carpeta_pruebas)):
        if nombre.endswith(".spec.luau"):
            with open(os.path.join(carpeta_pruebas, nombre), encoding="utf-8") as f:
                partes.append(f'archivo("{nombre}", function() -- {nombre}\n{f.read()}\nend)\n')
    partes.append(
        "for _, falla in FALLAS do print('FALLA  ' .. falla) end\n"
        "for _, v in VACIOS do print('VACIO  ' .. v .. ' no registró ninguna prueba') end\n"
        "print(string.format('%d pruebas, %d fallas', PRUEBAS, #FALLAS))\n"
        # Línea para máquinas: el verificador la lee junto con el código de salida.
        "print(string.format('RESULTADO_PRUEBAS archivos=%d pruebas=%d fallas=%d vacios=%d', ARCHIVOS, PRUEBAS, #FALLAS, #VACIOS))\n"
        "if #FALLAS > 0 or #VACIOS > 0 or PRUEBAS == 0 then error('pruebas fallidas o incompletas') end\n"
    )
    resultado = ejecutar(partes)
    sys.exit(resultado.returncode)


if __name__ == "__main__":
    main()
