--!strict
-- RanurasEquipo: las ranuras del equipo y cómo se agrupan (pedido del 25/12).
--
-- * Armadura (6): casco, pechera, pantalón, cinturón, botas y guantes. Suma
--   defensa física.
-- * Joyería (9): 4 anillos, 2 aros, collar y 2 brazaletes. Suma defensa mágica.
-- * Armas (2) y herramienta (1), como antes.
--
-- Un ítem dice en qué GRUPO va con su `SlotEquipo` (la primera ranura del
-- grupo: "Anillo1", "Aro1", "Brazalete1"). Al equiparlo cae en la primera
-- ranura libre del grupo; si están todas ocupadas, reemplaza la primera (o la
-- que se eligió al arrastrarlo).

local Types = require(script.Parent.Parent.Shared.Types)

type SlotEquipo = Types.SlotEquipo

export type Categoria = "Armadura" | "Joyeria" | "Arma" | "Herramienta"

local RanurasEquipo = {}

-- Orden en que se muestran y se recorren.
RanurasEquipo.Orden = {
	"Casco",
	"Pechera",
	"Pantalon",
	"Cinturon",
	"Botas",
	"Guantes",
	"Anillo1",
	"Anillo2",
	"Anillo3",
	"Anillo4",
	"Aro1",
	"Aro2",
	"Collar",
	"Brazalete1",
	"Brazalete2",
	"ArmaPrincipal",
	"ArmaSecundaria",
	"Herramienta",
} :: { SlotEquipo }

RanurasEquipo.Nombres = {
	Casco = "Casco",
	Pechera = "Pechera",
	Pantalon = "Pantalón",
	Cinturon = "Cinturón",
	Botas = "Botas",
	Guantes = "Guantes",
	Anillo1 = "Anillo 1",
	Anillo2 = "Anillo 2",
	Anillo3 = "Anillo 3",
	Anillo4 = "Anillo 4",
	Aro1 = "Aro 1",
	Aro2 = "Aro 2",
	Collar = "Collar",
	Brazalete1 = "Brazalete 1",
	Brazalete2 = "Brazalete 2",
	ArmaPrincipal = "Arma",
	ArmaSecundaria = "Secundaria",
	Herramienta = "Herramienta",
} :: { [string]: string }

-- Ranura -> grupo. Las ranuras que no se repiten son su propio grupo.
local GRUPO: { [string]: string } = {
	Anillo1 = "Anillo",
	Anillo2 = "Anillo",
	Anillo3 = "Anillo",
	Anillo4 = "Anillo",
	Aro1 = "Aro",
	Aro2 = "Aro",
	Brazalete1 = "Brazalete",
	Brazalete2 = "Brazalete",
}

local NOMBRE_GRUPO: { [string]: string } = { Anillo = "Anillo", Aro = "Aro", Brazalete = "Brazalete" }

local CATEGORIA: { [string]: Categoria } = {
	Casco = "Armadura",
	Pechera = "Armadura",
	Pantalon = "Armadura",
	Cinturon = "Armadura",
	Botas = "Armadura",
	Guantes = "Armadura",
	Anillo1 = "Joyeria",
	Anillo2 = "Joyeria",
	Anillo3 = "Joyeria",
	Anillo4 = "Joyeria",
	Aro1 = "Joyeria",
	Aro2 = "Joyeria",
	Collar = "Joyeria",
	Brazalete1 = "Joyeria",
	Brazalete2 = "Joyeria",
	ArmaPrincipal = "Arma",
	ArmaSecundaria = "Arma",
	Herramienta = "Herramienta",
}

local valida: { [string]: boolean } = {}
for _, slot in RanurasEquipo.Orden do
	valida[slot] = true
end

function RanurasEquipo.Valida(slot: any): boolean
	return typeof(slot) == "string" and valida[slot] == true
end

function RanurasEquipo.Grupo(slot: string): string
	return GRUPO[slot] or slot
end

function RanurasEquipo.Categoria(slot: string): Categoria?
	return CATEGORIA[slot]
end

-- Ranuras del grupo de `slot`, en orden.
function RanurasEquipo.DelGrupo(slot: string): { SlotEquipo }
	local grupo = RanurasEquipo.Grupo(slot)
	local res: { SlotEquipo } = {}
	for _, s in RanurasEquipo.Orden do
		if RanurasEquipo.Grupo(s) == grupo then
			table.insert(res, s)
		end
	end
	return res
end

-- Nombre para mostrar de donde va un ítem ("Anillo", "Pechera", "Arma").
function RanurasEquipo.NombreDestino(slot: string): string
	return NOMBRE_GRUPO[RanurasEquipo.Grupo(slot)] or RanurasEquipo.Nombres[slot] or slot
end

-- Ranura donde cae un ítem cuyo SlotEquipo es `slot`. `elegida` (opcional) es
-- la ranura donde lo soltó el jugador: vale si es del mismo grupo.
-- `ocupada(s)` dice si la ranura s ya tiene algo.
function RanurasEquipo.Destino(slot: string, elegida: string?, ocupada: (string) -> boolean): string?
	if not RanurasEquipo.Valida(slot) then
		return nil
	end
	local grupo = RanurasEquipo.DelGrupo(slot)
	if elegida ~= nil then
		for _, s in grupo do
			if s == elegida then
				return s
			end
		end
		return nil
	end
	for _, s in grupo do
		if not ocupada(s) then
			return s
		end
	end
	return grupo[1]
end

-- Perfiles guardados antes del 25/12: las dos ranuras de accesorio pasan a ser
-- los dos primeros anillos.
RanurasEquipo.Renombradas = { Accesorio1 = "Anillo1", Accesorio2 = "Anillo2" } :: { [string]: string }

return RanurasEquipo
