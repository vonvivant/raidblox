--!nocheck
-- Primera aparición, reintentos y abuso de pedidos (orden del 15/12, §8 y
-- §11) a nivel del coordinador. El modo degradado (Emergencia) depende de
-- Roblox y se cubre con contratos estáticos y el guion de Studio.

local CV = cargar("ReplicatedStorage/Modules/CoordinadorVida")
local RR = cargar("ReplicatedStorage/Modules/ReglasResurreccion")
local CFG = cargar("ReplicatedStorage/Configs/ReaparicionConfig")

local function entorno()
	local env = { T = 0, pendientes = {}, enVuelo = {}, max = 0, llamadas = 0, personaje = {} }
	env.c = CV.Nuevo({
		Ahora = function()
			return env.T
		end,
		Lanzar = function(fn)
			local co = coroutine.create(fn)
			assert(coroutine.resume(co))
		end,
		CargarPersonaje = function(j)
			env.enVuelo[j] = (env.enVuelo[j] or 0) + 1
			env.max = math.max(env.max, env.enVuelo[j])
			env.llamadas += 1
			local nuevo = { Id = env.llamadas }
			table.insert(env.pendientes, coroutine.running())
			local ok = coroutine.yield()
			env.enVuelo[j] -= 1
			if ok then
				env.personaje[j] = nuevo
				return true, nuevo
			end
			return false, nil
		end,
		Comprobar = function(j, p)
			return {
				Conectado = true,
				PersonajeEsperado = env.personaje[j] == p,
				Combatiente = true,
				Humanoid = true,
				HumanoidVivo = true,
				DelPersonaje = true,
				InstanciaCorrecta = true,
			}
		end,
		Publicar = function() end,
		Politica = function()
			return nil
		end,
	}, CFG)
	function env.volver(ok)
		local co = table.remove(env.pendientes, 1)
		assert(co, "sin carga pendiente")
		assert(coroutine.resume(co, ok))
	end
	function env.pulsos(hasta)
		while env.T < hasta do
			env.T += 0.5
			env.c:Pulso()
		end
	end
	return env
end

prueba("arranque 1-3: sin perfil no aparece; perfil (antes o después, repetido) aparece una vez", function()
	local e = entorno()
	e.c:Registrar("C") -- PlayerAdded
	e.pulsos(10)
	exigir(e.llamadas == 0, "apareció sin perfil")
	e.c:PerfilListo("C") -- PerfilCargado
	e.c:PerfilListo("C") -- repetido / ya cargado al engancharse
	e.pulsos(12)
	exigir(e.llamadas == 1, `{e.llamadas} primeras apariciones`)
	e.volver(true)
	exigir(e.c:De("C").Estado == "Vivo", "no quedó vivo")
end)

prueba("arranque 4: CharacterAdded/JugadorListo duplicado durante la primera carga no decide", function()
	local e = entorno()
	e.c:Registrar("C")
	e.c:PerfilListo("C")
	exigir(not e.c:AparicionExterna("C", true), "una aparición ajena se adelantó")
	e.volver(true)
	exigir(e.c:AparicionExterna("C", true) and e.c:De("C").Estado == "Vivo", "idempotente después")
end)

prueba("arranque 5-6: inicio lento y DataStore caído", function()
	local e = entorno()
	e.c:Registrar("C")
	e.pulsos(60)
	exigir(e.llamadas == 0 and select(2, e.c:Forzar("C")) == "SinPerfil", "personaje sin perfil (admin)")
	e.c:PerfilListo("C")
	e.volver(true)
	exigir(e.c:De("C").Estado == "Vivo", "inicio lento")
end)

prueba("arranque 7: desconexión antes del primer spawn", function()
	local e = entorno()
	e.c:Registrar("C")
	e.c:Olvidar("C")
	exigir(not e.c:PerfilListo("C") and e.llamadas == 0, "cargó a alguien que se fue")
end)

prueba("arranque 8-9: errores de la carga inicial se reintentan de a uno", function()
	local e = entorno()
	e.c:Registrar("C")
	e.c:PerfilListo("C")
	for _ = 1, 3 do
		e.volver(false)
		exigir(e.c:De("C").Estado == "SinPersonaje", "estado tras fallar")
		e.pulsos(e.T + CFG.Recuperacion + 0.5)
		exigir(#e.pendientes == 1, `{#e.pendientes} reintentos a la vez`)
	end
	e.volver(true)
	exigir(e.c:De("C").Estado == "Vivo" and e.max == 1 and e.c.Metricas.Reintentos == 3, "reintentos")
end)

prueba("remotes: reaparecer vivo, spam, pedido repetido y con una carga pendiente", function()
	local e = entorno()
	e.c:Registrar("C")
	e.c:PerfilListo("C")
	e.volver(true)
	exigir(select(2, e.c:Voluntaria("C")) == "Vivo", "reapareció estando vivo")
	local p = e.personaje.C
	e.c:Morir("C", p, p, RR.Nueva("D1", "C", Vector3.zero, 0, "I1"))
	e.T = 6
	local aceptados = 0
	for _ = 1, 20 do
		if e.c:Voluntaria("C") then
			aceptados += 1
		end
	end
	exigir(aceptados == 1, `{aceptados} aceptados por spam`)
	exigir(select(2, e.c:Forzar("C")) == "Ocupado", "carga encima de la pendiente")
	e.volver(true)
	exigir(select(2, e.c:Voluntaria("C")) == "Vivo", "repitió un pedido ya consumido")
	exigir(e.max == 1, "cargas en paralelo")
end)

prueba("remotes: DeathId ajeno o viejo y token falsificado", function()
	local e = entorno()
	for _, j in { "C", "D" } do
		e.c:Registrar(j)
		e.c:PerfilListo(j)
		e.volver(true)
	end
	local cC = RR.Nueva("DC", "C", Vector3.zero, 0, "I1")
	local cD = RR.Nueva("DD", "D", Vector3.zero, 0, "I1")
	e.c:Morir("C", e.personaje.C, e.personaje.C, cC)
	e.c:Morir("D", e.personaje.D, e.personaje.D, cD)
	RR.Reservar(cD, "token-legitimo1", "P", 0, 5)
	exigir(select(2, e.c:Revivir("C", cD, "token-legitimo1", {})) == "OtraMuerte", "usó la muerte de otro")
	exigir(select(2, e.c:Revivir("D", cD, "token-falsific", {})) == "SinReserva", "token falsificado")
	exigir(select(2, e.c:Revivir("C", cC, "token-legitimo1", {})) == "SinReserva", "token de otra muerte")
	exigir(e.llamadas == 2, "cargó con un pedido inválido")
end)
