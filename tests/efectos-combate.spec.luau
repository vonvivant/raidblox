--!nocheck
-- Las cuentas de los efectos del hito 3 (EfectosCombate): ralentización,
-- probabilidades con bonos y tope, controles sobre jefes y dosis de veneno.

local E = cargar("ReplicatedStorage/Modules/EfectosCombate")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

local function cerca(a, b)
	return math.abs(a - b) < 1e-9
end

prueba("efectos: ralentizar es un factor, con piso y sin acelerar", function()
	exigir(cerca(E.FactorRalentizar(35), 0.65), "35 % → factor 0,65")
	exigir(cerca(E.FactorRalentizar(100), 0.1), "una ralentización no inmoviliza: piso 0,1")
	exigir(cerca(E.FactorRalentizar(-50), 1), "un porcentaje negativo no acelera")
end)

prueba("efectos: Reflejo Veloz reconoce solo ralentizaciones", function()
	exigir(E.EsRalentizacion(E.PrefijoRalentizar .. "GolpeBajo"), "la de Golpe Bajo es ralentización")
	for _, otro in { "Inmovil", "Sigilo", "Ralentiza", "xRalentizar:GolpeBajo" } do
		exigir(not E.EsRalentizacion(otro), `{otro} no es una ralentización`)
	end
end)

prueba("efectos: bonos de probabilidad suman puntos, vencen y respetan el tope", function()
	local bonos = {
		{ Fuente = "InstintoAsesino", Stat = "Critico", Puntos = 30, Hasta = 10 },
		{ Fuente = "PosturaEvasiva", Stat = "Esquiva", Puntos = 20, Hasta = 4 },
	}
	exigir(cerca(E.Probabilidad(0.1, bonos, "Critico", 5, 0.75), 0.4), "10 % + 30 pp = 40 %")
	exigir(cerca(E.Probabilidad(0.1, bonos, "Critico", 10, 0.75), 0.1), "vencido en el instante de Hasta")
	exigir(cerca(E.Probabilidad(0.6, bonos, "Critico", 5, 0.75), 0.75), "no salta el tope")
	exigir(cerca(E.Probabilidad(0.25, bonos, "Esquiva", 1, 0.5), 0.45), "esquiva 25 % + 20 pp = 45 %")
	exigir(cerca(E.Probabilidad(0.1, {}, "Critico", 0, 0.75), 0.1), "sin bonos, la base")
end)

prueba("efectos: los topes de crítico y esquiva temporal están en la config", function()
	exigir(ClassConfig.CriticoMaximo == 0.75, "tope de crítico 75 %")
	exigir(
		ClassConfig.EsquivaMaximaTemporal > ClassConfig.EsquivaMaxima,
		"Postura Evasiva tiene margen sobre la esquiva base"
	)
	exigir(ClassConfig.FalloCeguera == 0.75, "un ciego falla 75 % de sus golpes físicos")
end)

prueba("efectos: los jefes sufren la mitad de un control", function()
	exigir(cerca(E.DuracionControl(4, 1), 4), "normal: 4 s")
	exigir(cerca(E.DuracionControl(4, 0.5), 2), "jefe: 2 s")
end)

prueba("efectos: las dosis de veneno suben de a una hasta el máximo", function()
	exigir(E.SumarDosis(1, 3) == 2, "1 → 2")
	exigir(E.SumarDosis(3, 3) == 3, "no pasa de 3")
	exigir(E.SumarDosis(1, 1) == 1, "un veneno de 1 dosis no se acumula")
	exigir(E.SumarDosis(5, 0) == 1, "un máximo inválido se trata como 1")
end)
