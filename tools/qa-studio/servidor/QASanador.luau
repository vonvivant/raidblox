--!nonstrict
-- Pruebas de humo motor/remote con un jugador en el place temporal.
local Sanador = {}

function Sanador.Ejecutar(ctx)
	local c, probar = ctx.Combatiente, ctx.Comprobar
	local CM, jugador = ctx.Combate, ctx.Jugador
	local confirmar = ctx.Cliente("Hola")
	if not probar("HE-ARR", confirmar.Hola == true, "Cliente conectado al canal local de pruebas") then
		return
	end
	ctx.Elegir("Healer")
	local x = c()
	if
		not probar(
			"HE-CLASE",
			x ~= nil and ctx.Datos.GetData(jugador).Clase == "Healer",
			"Clase Healer por ElegirClase"
		)
	then
		return
	end
	local npc = ctx.CrearMunieco("QA_Sanador", 6)
	local function preparar()
		ctx.Listo(x)
		CM.FijarRecurso(x, 1)
	end
	local function usar(i, objetivo)
		ctx.Cliente("Usar", i, objetivo)
	end

	preparar()
	local hp = npc.Humanoid.Health
	usar(1, npc.Modelo)
	probar(
		"HE-001",
		ctx.Esperar(function()
			return npc.Humanoid.Health < hp
		end, 2),
		"Castigo dañó al muñeco"
	)

	local curas = 0
	local conexion = CM.CuraAplicada:Connect(function(fuente, objetivo, real)
		if fuente == x and objetivo == x and real > 0 then
			curas += 1
		end
	end)
	preparar()
	x.Humanoid.Health = x.Humanoid.MaxHealth * 0.4
	usar(2, npc.Modelo)
	task.wait(1.5)
	probar(
		"HE-OBJ",
		curas == 0 and x.Casteo == nil and not CM.EnRecarga(jugador, "Sanar"),
		"El objetivo explícito hostil no activa autocura"
	)
	usar(2)
	probar("HE-002", ctx.Esperar(function()
		return curas > 0
	end, 3) and curas == 1, "Sanar sin objetivo produce una cura efectiva")

	preparar()
	x.Humanoid.Health = x.Humanoid.MaxHealth * 0.25
	local antes = curas
	usar(3)
	task.wait(0.5)
	probar("HE-003-A", curas == antes, "Renovar no da pulso inmediato")
	probar(
		"HE-003-B",
		ctx.Esperar(function()
			return curas > antes
		end, 3),
		"Renovar cumple el primer pulso"
	)
	conexion:Disconnect()

	local function veneno(fuente)
		CM.AplicarEfecto(fuente, x, {
			Tipo = "DanioTiempo",
			Escuela = "Magico",
			Base = 3,
			Escala = "Poder",
			Factor = 0,
			Duracion = 9,
			Intervalo = 3,
			Disipacion = { Nivel = 1, Disipable = true },
		}, "QA_Sanador_Veneno")
	end
	preparar()
	veneno(npc)
	npc.Modelo:SetAttribute("Rango", "RaidBoss")
	veneno(npc)
	usar(5)
	probar(
		"HE-005",
		ctx.Esperar(function()
			return #x.Periodicos == 1
		end, 2),
		"Se quita el normal y se conserva el marcado por rango Raid Boss"
	)

	preparar()
	usar(15)
	probar(
		"HE-015",
		ctx.Esperar(function()
			return x.Escudo > 0
		end, 2),
		"Escudo Reparador usa la absorción común"
	)
	CM.ReducirEscudo(x, x.Escudo)

	preparar()
	usar(22)
	local activo = ctx.Esperar(function()
		local texto = x.Modelo:GetAttribute("Efectos")
		return typeof(texto) == "string" and string.find(texto, "Último Aliento", 1, true) ~= nil
	end, 2)
	if activo then
		CM.DanioEntorno(x, x.Humanoid.MaxHealth * 100, "Magico")
	end
	probar(
		"HE-022",
		activo and CM.EstaVivo(x) and x.Humanoid.Health <= x.Humanoid.MaxHealth * 0.2,
		"Protección letal conserva vida antes de Died"
	)
	npc.Modelo:Destroy()
end

return Sanador
