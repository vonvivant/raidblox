--!nocheck
-- Costo efectivo de maná (hito K del Bardo, K.1). Pruebas PURAS de
-- EfectosCombate.CostoEfectivo / PuedePagar y de cómo se compone con los
-- descuentos del Bardo. Que el motor valide, cobre y reembolse con ESE
-- número lo atan contratos de tests/estaticas.py.

local EC = cargar("ReplicatedStorage/Modules/EfectosCombate")
local B = cargar("ReplicatedStorage/Configs/BardoBufonConfig")
local E = cargar("ReplicatedStorage/Modules/EstadosBardo")
local R = cargar("ReplicatedStorage/Modules/ReglasBardo")

local HECHIZO = { Id = "Bola", CostoMana = 100, Efectos = { { Tipo = "Danio", Escuela = "Magico" } } }

local function zapateo()
	local e = E.Nuevo()
	E.AplicarBuff(e, "ZapateoArcanista", "1", 0, B.Balance.DuracionBuff)
	return e
end

prueba("costo efectivo: 100 con −20 % es 80", function()
	exigir(EC.CostoEfectivo(100, 0.8) == 80, "80")
	exigir(EC.CostoEfectivo(100, 1) == 100, "sin descuento")
end)

prueba("costo efectivo: maná por debajo del costo efectivo no alcanza", function()
	exigir(not EC.PuedePagar(79, EC.CostoEfectivo(100, 0.8)), "79 < 80")
end)

prueba("costo efectivo: maná exactamente igual alcanza", function()
	exigir(EC.PuedePagar(80, EC.CostoEfectivo(100, 0.8)), "80 = 80")
end)

prueba("costo efectivo: maná ENTRE el efectivo y el base alcanza (el defecto del K.1)", function()
	local costo = EC.CostoEfectivo(100, 0.8)
	exigir(EC.PuedePagar(90, costo), "90 ≥ 80")
	exigir(not EC.PuedePagar(90, 100), "contra el base no alcanzaba")
end)

prueba("costo efectivo: maná suficiente para el base también alcanza", function()
	exigir(EC.PuedePagar(150, EC.CostoEfectivo(100, 0.8)), "150")
end)

prueba("costo efectivo: dos descuentos compatibles se multiplican una sola vez", function()
	-- Talento −6 % × Zapateo −20 % = 0,752 → 75 (no 74 ni 100 − 26).
	local factor = 0.94 * R.Costo(zapateo(), 1, HECHIZO)
	exigir(EC.CostoEfectivo(100, factor) == 75, `salió {EC.CostoEfectivo(100, factor)}`)
end)

prueba("costo efectivo: los buffs que cambian durante un casteo cuentan al cobrar", function()
	local e = zapateo()
	local alEmpezar = EC.CostoEfectivo(100, R.Costo(e, 1, HECHIZO))
	local alTerminar = EC.CostoEfectivo(100, R.Costo(e, B.Balance.DuracionBuff, HECHIZO)) -- venció
	exigir(alEmpezar == 80 and alTerminar == 100, "se revalida con el costo del momento del cobro")
	exigir(not EC.PuedePagar(90, alTerminar), "con 90 ya no alcanza al terminar: se rechaza sin cobrar")
end)

prueba("costo efectivo: valores inválidos no regalan ni rompen", function()
	exigir(EC.CostoEfectivo(100, 0 / 0) == 100, "factor NaN vale 1")
	exigir(EC.CostoEfectivo(100, math.huge) == 100, "factor infinito vale 1")
	exigir(EC.CostoEfectivo(100, -1) == 100, "factor negativo vale 1")
	exigir(EC.CostoEfectivo(0, 0.5) == 0, "gratis sigue gratis")
	exigir(EC.CostoEfectivo(-5, 1) == 0, "nunca negativo")
	exigir(EC.CostoEfectivo(0 / 0, 1) == 0, "base NaN: 0")
	exigir(EC.CostoEfectivo(math.huge, 1) == math.huge, "base infinita: imposible de pagar")
	exigir(not EC.PuedePagar(0 / 0, 0), "maná NaN no paga")
	exigir(EC.CostoEfectivo(99, 0.8) == 79, "redondeo hacia abajo, siempre igual")
end)

prueba("costo efectivo: el descuento del Bardo nunca baja de la mitad ni toca un golpe físico", function()
	exigir(
		R.Costo(zapateo(), 1, { Id = "Golpe", Efectos = { { Tipo = "Danio", Escuela = "Fisico" } } }) == 1,
		"físico"
	)
	exigir(R.Costo(zapateo(), 1, HECHIZO) >= 0.5, "acotado")
end)

prueba("costo efectivo: el costo de las 30 del Bardo y de las demás clases es finito y entero", function()
	local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
	for clase, def in ClassConfig.Clases do
		for _, h in def.Habilidades do
			local c = EC.CostoEfectivo(h.CostoMana, 1)
			exigir(c == math.floor(c) and c >= 0 and c < math.huge, `{clase}.{h.Id}`)
			exigir(c == h.CostoMana, `{clase}.{h.Id}: sin descuento el costo no cambia`)
		end
	end
end)
