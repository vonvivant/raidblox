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

prueba("detección: Vanish solo lo ve un TrueSight; el resto, como siempre", function()
	local D = ClassConfig.DeteccionSigilo
	local comun = { Jefe = false, Elite = false, Alerta = false, TrueSight = false }
	local jefe = { Jefe = true, Elite = true, Alerta = false, TrueSight = false }
	local raid = { Jefe = true, Elite = true, Alerta = false, TrueSight = true }
	exigir(E.ParametrosDeteccion(D, comun, true) == nil, "un común no ve Vanish")
	exigir(E.ParametrosDeteccion(D, jefe, true) == nil, "un jefe sin TrueSight no ve Vanish")
	local r, a = E.ParametrosDeteccion(D, raid, true)
	exigir(
		r == math.max(D.TrueSight.Radio, D.RadioJefe) and a == math.max(D.TrueSight.MedioAngulo, D.MedioAnguloJefe),
		"un Raid Boss con TrueSight lo ve con sus parámetros"
	)
	local rc, ac = E.ParametrosDeteccion(D, comun, false)
	exigir(rc == D.Radio and ac == D.MedioAngulo, "común vs sigilo básico: sin cambios")
	local rj = E.ParametrosDeteccion(D, jefe, false)
	exigir(rj == D.RadioJefe, "jefe vs sigilo básico: sin cambios")
	local alerta = { Jefe = false, Elite = true, Alerta = true, TrueSight = false }
	exigir(E.ParametrosDeteccion(D, alerta, false) == D.RadioElite * D.FactorAlerta, "élite alertado")
	exigir(D.TrueSight.Radio > 0 and D.TrueSight.MedioAngulo > 0, "TrueSight configurable")
end)

------------------------------------------------------------------------
-- Hito 5
------------------------------------------------------------------------

prueba("hito 5: ticks restantes de un veneno", function()
	exigir(E.TicksRestantes(10, 14, 1) == 5, "10,11,12,13,14")
	exigir(E.TicksRestantes(10, 10, 1) == 1, "uno justo en el límite")
	exigir(E.TicksRestantes(11, 10, 1) == 0, "vencido")
	exigir(E.TicksRestantes(0, 10, 0) == 0, "intervalo inválido")
end)

prueba("hito 5: detonación del Festín", function()
	exigir(E.DanioDetonacion(10, 3, 1.5) == 45, "10 x 3 ticks x 1,5")
	exigir(E.DanioDetonacion(10, 0, 1.5) == 0, "sin ticks, nada")
	exigir(E.DanioDetonacion(-5, 3, 1.5) == 0, "nunca negativo")
end)

prueba("hito 5: Eclipse por categoría, con lo más protegido mandando", function()
	local f = { Comun = 0.25, Elite = 0.1, Jefe = 0.04, RaidBoss = 0.02, Jugador = 0.2 }
	exigir(
		E.CategoriaEclipse({ Jugador = false, RaidBoss = true, Jefe = true, Elite = true }) == "RaidBoss",
		"raid boss"
	)
	exigir(E.CategoriaEclipse({ Jugador = false, RaidBoss = false, Jefe = true, Elite = true }) == "Jefe", "jefe")
	exigir(
		E.CategoriaEclipse({ Jugador = true, RaidBoss = false, Jefe = false, Elite = false }) == "Jugador",
		"jugador"
	)
	exigir(E.CategoriaEclipse({ Jugador = false, RaidBoss = false, Jefe = false, Elite = false }) == "Comun", "común")
	exigir(E.DanioEclipse(100000, f, "RaidBoss") == 2000, "2 % de un Raid Boss de 100 000")
	exigir(E.DanioEclipse(50000, f, "Jefe") == 2000, "4 % de un jefe de 50 000")
	exigir(E.DanioEclipse(1000, f, "Comun") == 250, "25 % de un común")
	exigir(E.DanioEclipse(1000, f, "Desconocida") == 0, "sin fracción configurada, nada")
	exigir(E.DanioEclipse(1000, { Comun = 5 }, "Comun") == 1000, "nunca más que la vida máxima")
end)

prueba("hito 5: Sifón cura solo daño real y no pasa la vida máxima", function()
	exigir(E.CuraSifon(100, 0.5, 400, 1000) == 50, "50 % de 100")
	exigir(E.CuraSifon(100, 0.5, 980, 1000) == 20, "solo lo que falta")
	exigir(E.CuraSifon(0, 0.5, 400, 1000) == 0, "golpe absorbido o fallado: nada")
	exigir(E.CuraSifon(100, 0.5, 1000, 1000) == 0, "con la vida llena, nada")
end)

prueba("hito 5: silencio con rendimientos decrecientes", function()
	exigir(E.DuracionConRendimientos(12, 10, 0, 0) == 12, "primero entero")
	exigir(E.DuracionConRendimientos(12, 25, 22, 25.5) == 0, "en la ventana de inmunidad, nada")
	exigir(E.DuracionConRendimientos(12, 15, 22, 25) == 12, "todavía silenciado: se renueva")
	exigir(E.DuracionConRendimientos(12, 26, 22, 25) == 12, "pasada la ventana, de nuevo")
end)

prueba("hito 5: Danza acelera con piso (límite de ataques por segundo)", function()
	exigir(math.abs(E.Acelerado(2.5, 0.5, 0.4) - 1.25) < 1e-9, "recarga de 2,5 s a la mitad")
	exigir(math.abs(E.Acelerado(0.8, 0.5, 0.4) - 0.4) < 1e-9, "bloqueo global 0,8 → 0,4")
	exigir(math.abs(E.Acelerado(0.6, 0.1, 0.4) - 0.4) < 1e-9, "nunca baja del piso")
	exigir(math.abs(E.Acelerado(0.3, 0.5, 0.4) - 0.3) < 1e-9, "lo que ya estaba debajo del piso no se acelera")
	exigir(math.abs(E.Acelerado(600, 0.5, 0.4) - 300) < 1e-9, "la cuenta; el motor solo la aplica a ataques")
end)

prueba("hito 5: el Legado se consume una sola vez, aun con dos golpes letales juntos", function()
	local p = { Hasta = 30, Usada = false }
	exigir(E.ConsumirProteccion(p, 10) == true, "el primero la consume")
	exigir(E.ConsumirProteccion(p, 10) == false, "el segundo golpe letal del mismo instante, no")
	exigir(E.ConsumirProteccion({ Hasta = 30, Usada = false }, 30) == false, "vencida, no")
	exigir(E.ConsumirProteccion(nil, 0) == false, "sin protección, no")
end)

prueba("hito 5: recorrido de la Cadena: distintos, válidos, al alcance", function()
	local V = Vector3.new
	local cand = {
		{ Id = "a", Posicion = V(0, 0, 0), Valido = true },
		{ Id = "b", Posicion = V(10, 0, 0), Valido = true },
		{ Id = "c", Posicion = V(15, 0, 0), Valido = false }, -- otra instancia, o tras una puerta
		{ Id = "d", Posicion = V(25, 0, 0), Valido = true },
		{ Id = "e", Posicion = V(60, 0, 0), Valido = true }, -- lejos
	}
	local r = E.RecorridoCadena(cand, "a", 3, 20)
	exigir(#r == 3 and r[1] == "a" and r[2] == "b" and r[3] == "d", table.concat(r, ","))
	local r2 = E.RecorridoCadena(cand, "a", 5, 20)
	exigir(#r2 == 3, "no salta a uno fuera del alcance ni repite")
	exigir(#E.RecorridoCadena(cand, "c", 3, 20) == 0, "si el primero no es válido, nada")
	local solo = E.RecorridoCadena({ { Id = "a", Posicion = V(0, 0, 0), Valido = true } }, "a", 3, 20)
	exigir(#solo == 1, "con un solo enemigo, un solo golpe")
end)

------------------------------------------------------------------------
-- Hito 6: piezas del motor extraídas y rangos
------------------------------------------------------------------------

local function veneno(fuente, nombre, cantidad, siguiente, hasta)
	return {
		Tipo = "Danio",
		Veneno = nombre,
		Fuente = fuente,
		Cantidad = cantidad,
		Siguiente = siguiente,
		Hasta = hasta,
		Intervalo = 1,
		Escuela = "Fisico",
		Dosis = 1,
	}
end

prueba("hito 6: Festín con venenos de varios jugadores, solo los propios", function()
	local A, B = { id = "A" }, { id = "B" }
	local lista = {
		veneno(A, "Corte", 6, 10, 14), -- 5 ticks
		veneno(B, "Corte", 9, 10, 14), -- de otro jugador
		{ Tipo = "Danio", Veneno = nil, Fuente = A, Cantidad = 3, Siguiente = 10, Hasta = 14, Intervalo = 1 }, -- sin nombre
		veneno(A, "Tormenta", 4, 10, 9.5), -- vencido
		{ Tipo = "Cura", Fuente = A, Cantidad = 5, Siguiente = 10, Hasta = 14, Intervalo = 1 },
	}
	local sacados = E.ExtraerVenenos(lista, function(f)
		return f == A
	end, 10)
	exigir(#sacados == 1 and sacados[1].Restante == 30, `solo el veneno con nombre propio y vigente: {#sacados}`)
	exigir(#lista == 4, "el resto sigue en el objetivo")
	exigir(#E.ExtraerVenenos(lista, function(f)
		return f == A
	end, 10) == 0, "una segunda detonación simultánea no encuentra nada")
	local deB = E.ExtraerVenenos(lista, function(f)
		return f == B
	end, 10)
	exigir(#deB == 1 and deB[1].Restante == 45, "el veneno de B sigue siendo de B")
end)

prueba("hito 6: política de fuentes del Festín", function()
	exigir(E.VenenoDetonable("Propios", true, false), "lo propio, siempre")
	exigir(not E.VenenoDetonable("Propios", false, true), "lo del grupo, no por defecto")
	exigir(E.VenenoDetonable("Grupo", false, true), "con la política Grupo, sí")
	exigir(not E.VenenoDetonable("Grupo", false, false), "lo de un extraño, nunca")
	exigir(not E.VenenoDetonable("Cualquiera", false, true), "una política desconocida no abre nada")
end)

prueba("hito 6: golpe letal y prevención de muerte, con golpes simultáneos", function()
	local p = { Hasta = 100, Usada = false }
	local function legado()
		if E.ConsumirProteccion(p, 10) then
			return 500
		end
		return nil
	end
	local vida, prevenido = E.ResolverGolpe(80, 1000, 300, { legado })
	exigir(prevenido and vida == 500, "el primer golpe letal se previene y queda en 50 %")
	vida, prevenido = E.ResolverGolpe(vida, 1000, 900, { legado })
	exigir(not prevenido and vida == 0, "el segundo golpe letal mata: la protección ya se usó")
	vida, prevenido = E.ResolverGolpe(800, 1000, 100, { legado })
	exigir(not prevenido and vida == 700, "un golpe no letal no consulta prevenciones")
	local roto = function()
		error("falla")
	end
	vida, prevenido = E.ResolverGolpe(10, 1000, 50, { roto })
	exigir(not prevenido and vida == 0, "una prevención rota no salva ni tumba el combate")
	vida = E.ResolverGolpe(10, 1000, 50, {
		function()
			return 5000
		end,
	})
	exigir(vida == 1000, "nunca por encima de la vida máxima")
	vida = E.ResolverGolpe(10, 1000, 50, {
		function()
			return 0.4
		end,
	})
	exigir(vida == 1, "una prevención que actúa nunca deja la vida en 0")
	vida = E.ResolverGolpe(10, 1000, 50, {
		function()
			return 0
		end,
		function()
			return 300
		end,
	})
	exigir(vida == 300, "una prevención que no actúa deja pasar a la siguiente")
end)

prueba("hito 6: quién es jefe sale de metadatos explícitos", function()
	exigir(E.RangoDe("Jefe", nil, nil, nil) == "Jefe", "atributo Rango")
	exigir(E.RangoDe(nil, true, nil, true) == "RaidBoss", "RaidBlox sin Rango (compatibilidad)")
	exigir(E.RangoDe(nil, nil, true, true) == "Jefe", "JefeMazmorra sin Rango (compatibilidad)")
	exigir(E.RangoDe(nil, nil, nil, true) == "Elite", "élite")
	exigir(E.RangoDe("Inventado", nil, nil, nil) == "Comun", "valor inválido: común")
	exigir(E.EsJefe("Jefe") and E.EsJefe("RaidBoss") and not E.EsJefe("Elite") and not E.EsJefe("Comun"), "EsJefe")
	exigir(E.InmunePorRango("Jefe", "Inmovilizar") and E.InmunePorRango("RaidBoss", "Empujar"), "jefes no se mueven")
	exigir(not E.InmunePorRango("Elite", "Inmovilizar"), "un élite sí")
	exigir(not E.InmunePorRango("Jefe", "Aturdir"), "el aturdimiento tiene su propia resistencia numérica")
	exigir(
		E.FactorControlPorRango("Jefe", 0.5) == 0.5 and E.FactorControlPorRango("Comun", 0.5) == 1,
		"factor de control"
	)
	exigir(ClassConfig.ReduccionControlJefe == 0.5, "configurable")
end)

prueba("hito 6: una fase protegida rechaza daño y controles, no curas", function()
	for _, t in
		{
			"Danio",
			"DanioTiempo",
			"Aturdir",
			"Silenciar",
			"Interrumpir",
			"Inmovilizar",
			"Ralentizar",
			"Cegar",
			"Provocar",
			"Empujar",
		}
	do
		exigir(E.EsHostil(t), `{t} es hostil`)
	end
	for _, t in { "Cura", "CuraTiempo", "Aura", "Bono", "Escudo", "Invisible", "LimpiarRalentizaciones" } do
		exigir(not E.EsHostil(t), `{t} no es hostil`)
	end
end)

------------------------------------------------------------------------
-- 08/12: jefes de mazmorra con resistencia al aturdimiento
------------------------------------------------------------------------

prueba("aturdimiento: jefes y Raid Bosses resisten la mitad; comunes, élites y jugadores no", function()
	local r = ClassConfig.ReduccionAturdirJefe
	exigir(r == 0.5, "0,5, como los Raid Bosses")
	exigir(E.ResistenciaAturdir("Jefe", r) == 0.5, "jefe de mazmorra")
	exigir(E.ResistenciaAturdir("RaidBoss", r) == 0.5, "Raid Boss, igual que antes")
	exigir(
		E.ResistenciaAturdir("Elite", r) == 1 and E.ResistenciaAturdir("Comun", r) == 1,
		"élites y comunes sin cambio"
	)
	local I = ClassConfig.InmunidadAturdir
	local hasta = E.Aturdimiento(4, 1, 10, 0, 0, I)
	exigir(hasta == 14, "común o jugador: 4 s completos")
	hasta = E.Aturdimiento(4, E.ResistenciaAturdir("Jefe", r), 10, 0, 0, I)
	exigir(hasta == 12, "jefe de mazmorra: 2 s")
end)

prueba("aturdimiento: los rendimientos decrecientes siguen igual", function()
	local I = ClassConfig.InmunidadAturdir
	local hasta, inmune = E.Aturdimiento(2, 0.5, 10, 0, 0, I)
	exigir(hasta == 11 and inmune == 11 + I, "1 s y la ventana de inmunidad")
	exigir(E.Aturdimiento(2, 0.5, 11.5, hasta, inmune, I) == nil, "en la ventana: no entra")
	exigir(E.Aturdimiento(2, 0.5, 10.5, hasta, inmune, I) == 11.5, "todavía aturdido: se extiende")
	exigir(E.Aturdimiento(2, 0.5, inmune, hasta, inmune, I) == inmune + 1, "pasada la ventana, de nuevo")
end)
