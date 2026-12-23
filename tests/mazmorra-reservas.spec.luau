--!nocheck
-- Reservas de mazmorras derrotadas y caída total del grupo (orden del 15/12,
-- 19:37, hito 3). Lo que hace Resurrecciones.DerrotaDeInstancia y
-- Resurrecciones.CaidaTotal, sobre el coordinador real: anular, cancelar,
-- avisar una vez y reaparecer a los 5 s sin ninguna carga superpuesta.

local CV = cargar("ReplicatedStorage/Modules/CoordinadorVida")
local RV = cargar("ReplicatedStorage/Modules/ReglasVida")
local RR = cargar("ReplicatedStorage/Modules/ReglasResurreccion")
local CFG = cargar("ReplicatedStorage/Configs/ReaparicionConfig")

local MAZ = "mazmorra:1"
local OTRA = "mazmorra:2"

local function entorno()
	local env =
		{ T = 0, personaje = {}, pendientes = {}, diferir = false, llamadas = 0, enVuelo = {}, max = 0, eventos = {} }
	env.c = CV.Nuevo({
		Ahora = function()
			return env.T
		end,
		Lanzar = function(fn)
			local co = coroutine.create(fn)
			assert(coroutine.resume(co))
		end,
		CargarPersonaje = function(j)
			env.llamadas += 1
			env.enVuelo[j] = (env.enVuelo[j] or 0) + 1
			env.max = math.max(env.max, env.enVuelo[j])
			local nuevo = { Id = env.llamadas }
			if env.diferir then
				table.insert(env.pendientes, { co = coroutine.running(), j = j })
				coroutine.yield()
			end
			env.enVuelo[j] -= 1
			env.personaje[j] = nuevo
			return true, nuevo
		end,
		Comprobar = function(j, personaje)
			return {
				Conectado = true,
				PersonajeEsperado = env.personaje[j] == personaje,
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
		Registrar = function(evento)
			env.eventos[evento] = (env.eventos[evento] or 0) + 1
		end,
	}, CFG)
	function env.entrar(j)
		env.c:Registrar(j)
		env.c:PerfilListo(j)
	end
	function env.matar(j, instancia)
		local caida = RR.Nueva(`D-{j}-{env.T}`, j, Vector3.zero, env.T, instancia or MAZ)
		local p = env.personaje[j]
		exigir(env.c:Morir(j, p, p, caida), "no murió")
		return caida
	end
	function env.reservar(j, token, ejecutor, ttl)
		local v = env.c:De(j)
		return RV.Reservar(v, v.Caida, token, ejecutor, env.T, ttl or 60, CFG.MaxReservas)
	end
	function env.volver(j)
		for i, p in env.pendientes do
			if p.j == j then
				table.remove(env.pendientes, i)
				assert(coroutine.resume(p.co))
				return
			end
		end
		error("sin carga pendiente de " .. j)
	end
	function env.avanzar(hasta)
		while env.T < hasta do
			env.T = math.min(hasta, env.T + 0.5)
			env.c:Pulso()
		end
	end
	-- Un lanzador como el Paladín: al terminar el casteo revive con su token;
	-- si no arranca o termina mal, devuelve el costo una vez (devolverTodo).
	function env.lanzador(nombre)
		local l = { Nombre = nombre, reembolsos = 0, devuelto = false, resultados = 0 }
		function l.devolver()
			if l.devuelto then
				return
			end
			l.devuelto = true
			l.reembolsos += 1
		end
		function l.terminarCasteo(j, caida, token)
			local ok = env.c:Revivir(j, caida, token, {
				AlTerminar = function(bien)
					l.resultados += 1
					if not bien then
						l.devolver()
					end
				end,
			})
			if not ok then
				l.devolver()
			end
			return ok
		end
		return l
	end
	-- Lo que hace Resurrecciones.DerrotaDeInstancia: anula y agrupa avisos.
	function env.derrota(js, instancia)
		local avisos = {}
		for _, j in js do
			local a = env.c:AnularResurreccion(j, instancia or MAZ, CFG.Rapida)
			if a and a.Ejecutor ~= nil and (a.Token ~= nil or a.EnCurso) then
				avisos[a.Ejecutor] = (avisos[a.Ejecutor] or 0) + 1
			end
		end
		return avisos
	end
	return env
end

prueba("mazmorra: derrota con una reserva activa anula, avisa y reaparece a los 5 s", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	local id = c.DeathId
	e.T = 30
	exigir(e.reservar("A", "token-paladin-1", "Paladin", 60), "reserva")
	local pal = e.lanzador("Paladin")
	local avisos = e.derrota({ "A" })
	exigir(avisos.Paladin == 1, "no se avisó al Paladín")
	exigir(c.Estado == "Invalida" and c.DeathId == id and e.c:De("A").Caida == c, "la muerte perdió su identidad")
	exigir(e.c:De("A").Vence == 30 + CFG.Rapida and not e.c:De("A").Revivible, "no quedó la reaparición rápida")
	exigir(e.eventos.ResurreccionAnulada == 1, "sin evento")
	-- El casteo termina después: no revive, se devuelve una vez.
	e.T = 32
	exigir(not pal.terminarCasteo("A", c, "token-paladin-1"), "revivió en una mazmorra derrotada")
	exigir(pal.reembolsos == 1, "reembolso")
	exigir(not e.reservar("A", "token-otro-12345", "Otro", 5), "reservó una muerte anulada")
	-- La reserva vieja (TTL 60) no posterga nada.
	e.avanzar(30 + CFG.Rapida - 0.5)
	exigir(e.c:De("A").Estado == "Caido", "reapareció antes de los 5 s")
	e.avanzar(30 + CFG.Rapida)
	exigir(e.c:De("A").Estado == "Vivo", "la reserva vieja postergó la reaparición")
	exigir(e.max == 1, "dos cargas físicas")
end)

prueba("mazmorra: derrota con varias reservas avisa una vez a cada reanimador", function()
	local e = entorno()
	for _, j in { "A", "B", "C" } do
		e.entrar(j)
		e.matar(j)
	end
	e.T = 20
	e.reservar("A", "token-pal-aaaa", "PalX")
	e.reservar("B", "token-pal-bbbb", "PalX")
	e.reservar("C", "token-chat-ccc", "Chatarrero", 2)
	local avisos = e.derrota({ "A", "B", "C" })
	exigir(avisos.PalX == 2 and avisos.Chatarrero == 1, "avisos agrupados")
	e.avanzar(20 + CFG.Rapida)
	for _, j in { "A", "B", "C" } do
		exigir(e.c:De(j).Estado == "Vivo", `{j} no reapareció a los 5 s`)
	end
	exigir(e.max == 1, "superposición")
end)

prueba("mazmorra: la derrota no toca otras instancias ni caídas consumidas ni a los vivos", function()
	local e = entorno()
	for _, j in { "A", "B", "V", "R" } do
		e.entrar(j)
	end
	local cOtra = e.matar("A", OTRA)
	e.T = 5
	e.reservar("A", "token-otra-inst", "PalOtro")
	-- R revivido antes de la derrota: su caída quedó consumida.
	local cR = e.matar("R")
	e.reservar("R", "token-revivido1", "Pal")
	exigir(e.c:Revivir("R", cR, "token-revivido1"), "revivir R")
	exigir(cR.Estado == "Consumida", "R no se consumió")
	local avisos = e.derrota({ "A", "B", "V", "R" })
	exigir(next(avisos) == nil, "avisó por otra instancia o por una consumida")
	exigir(cOtra.Estado == "Reservado" and e.c:De("A").Revivible, "tocó una caída de otra mazmorra")
	exigir(cR.Estado == "Consumida" and e.c:De("R").Estado == "Vivo", "tocó una caída consumida")
	exigir(e.c:De("V").Estado == "Vivo", "tocó a un vivo")
	exigir((e.eventos.ResurreccionAnulada or 0) == 0, "eventos de más")
end)

prueba("mazmorra: caída total con intentos cancela solo las reservas que no se pueden completar", function()
	local e = entorno()
	for _, j in { "A", "B" } do
		e.entrar(j)
		e.matar(j)
	end
	e.T = 40
	local cA, cB = e.c:De("A").Caida, e.c:De("B").Caida
	e.reservar("A", "token-muerto-aa", "PalMuerto")
	e.reservar("B", "token-vivo-bbbb", "PalVivo", 20)
	-- Lo que hace Resurrecciones.CaidaTotal: PalMuerto no puede terminar.
	local a = e.c:CancelarReserva("A", "CaidaTotal")
	exigir(a and a.Ejecutor == "PalMuerto" and a.Token == "token-muerto-aa", "cancelación")
	exigir(e.c:CancelarReserva("A", "CaidaTotal") == nil, "cancelar dos veces")
	e.c:Acortar("A", CFG.Rapida)
	e.c:Acortar("B", CFG.Rapida)
	exigir(cA.Estado == "Caido" and cA.DeathId == "D-A-0" and e.c:De("A").Revivible, "la muerte dejó de ser la misma")
	-- A reaparece justo a los 5 s; B espera a su reanimador vivo (como mucho 10 s).
	e.avanzar(40 + CFG.Rapida)
	exigir(e.c:De("A").Estado == "Vivo", "la reserva cancelada postergó a A")
	exigir(e.c:De("B").Estado == "Caido" and cB.Estado == "Reservado", "B no esperó a su reanimador")
	local pal = e.lanzador("PalVivo")
	exigir(pal.terminarCasteo("B", cB, "token-vivo-bbbb"), "el reanimador vivo no pudo completar")
	exigir(e.c:De("B").Estado == "Vivo" and pal.reembolsos == 0, "resultado de B")
	exigir(e.max == 1, "superposición")
end)

prueba("mazmorra: revive en una mazmorra que sigue activa no cambia", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 50
	e.reservar("A", "token-activa-11", "Pal", 5)
	local pal = e.lanzador("Pal")
	e.T = 52
	exigir(pal.terminarCasteo("A", c, "token-activa-11"), "no revivió")
	exigir(e.c:De("A").Estado == "Vivo" and c.Estado == "Consumida" and pal.reembolsos == 0, "resultado")
end)

prueba("mazmorra: derrota con la resurrección ya cargando el personaje no lanza otra carga", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 60
	e.reservar("A", "token-encurso-1", "Pal", 5)
	local pal = e.lanzador("Pal")
	e.diferir = true
	local antes = e.llamadas
	exigir(pal.terminarCasteo("A", c, "token-encurso-1"), "no arrancó")
	exigir(c.Estado == "Reviviendo" and e.c:FisicaPendiente("A"), "no está cargando")
	local avisos = e.derrota({ "A" })
	exigir(avisos.Pal == 1, "no se avisó")
	exigir(e.llamadas == antes + 1 and e.c:FisicaPendiente("A"), "lanzó otra carga o soltó la física")
	exigir(c.Estado == "Invalida", "no quedó invalidada")
	-- La carga vuelve: la validación la rechaza; resultado y reembolso una vez.
	e.volver("A")
	exigir(pal.resultados == 1 and pal.reembolsos == 1, `resultados {pal.resultados}, reembolsos {pal.reembolsos}`)
	exigir(c.Estado == "Invalida" and e.c:De("A").Estado == "Caido", "confirmó una resurrección anulada")
	-- Reaparece por la recuperación (3 s), con la física libre y de a una.
	e.diferir = false
	e.avanzar(e.T + CFG.Rapida)
	exigir(e.c:De("A").Estado == "Vivo" and e.max == 1, "no reapareció o superpuso cargas")
	exigir(pal.resultados == 1 and pal.reembolsos == 1, "resultado repetido")
end)

prueba("mazmorra: derrota con la carga colgada después del timeout lógico", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 10
	e.reservar("A", "token-colgada-1", "Pal", 5)
	local pal = e.lanzador("Pal")
	e.diferir = true
	pal.terminarCasteo("A", c, "token-colgada-1")
	e.avanzar(10 + CFG.TimeoutCarga + 1) -- la operación vence; la física sigue
	exigir(pal.resultados == 1 and pal.reembolsos == 1 and e.c:FisicaPendiente("A"), "timeout")
	e.derrota({ "A" })
	e.avanzar(e.T + 10)
	exigir(e.c:FisicaPendiente("A") and e.llamadas == 2, "otra carga encima de la colgada")
	e.diferir = false
	e.volver("A") -- vuelve tarde: se reconcilia, sin revivir
	exigir(e.c:De("A").Estado == "Vivo" and c.Estado == "Invalida", "la reconciliación consumió la muerte")
	exigir(pal.resultados == 1 and pal.reembolsos == 1 and e.max == 1, "resultados")
end)

prueba("mazmorra: dos Paladines sobre el mismo caído en una derrota", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 15
	exigir(e.reservar("A", "token-pal1-aaa", "Pal1"), "Pal1")
	exigir(not e.reservar("A", "token-pal2-bbb", "Pal2"), "dos reservas")
	local p1, p2 = e.lanzador("Pal1"), e.lanzador("Pal2")
	local avisos = e.derrota({ "A" })
	exigir(avisos.Pal1 == 1 and avisos.Pal2 == nil, "avisos")
	p1.terminarCasteo("A", c, "token-pal1-aaa")
	p2.terminarCasteo("A", c, "token-pal2-bbb")
	exigir(p1.reembolsos == 1 and p2.reembolsos == 1, "cada uno recupera lo suyo una vez")
	exigir(c.Estado == "Invalida" and e.c.Metricas.ResurreccionesOk == 0, "alguien revivió")
end)

prueba("mazmorra: Paladín y Chatarrero a la vez cuando llega la derrota", function()
	local e = entorno()
	for _, j in { "A", "B" } do
		e.entrar(j)
		e.matar(j)
	end
	local cA, cB = e.c:De("A").Caida, e.c:De("B").Caida
	e.T = 25
	e.reservar("A", "token-paladin-a", "Paladin", 5)
	-- El Chatarrero reserva y arranca en el acto (carga en vuelo).
	e.reservar("B", "token-chatarr-b", "Chatarrero", 2)
	local chat = e.lanzador("Chatarrero")
	e.diferir = true
	exigir(chat.terminarCasteo("B", cB, "token-chatarr-b"), "Chatarrero")
	local avisos = e.derrota({ "A", "B" })
	exigir(avisos.Paladin == 1 and avisos.Chatarrero == 1, "avisos")
	e.volver("B")
	local pal = e.lanzador("Paladin")
	e.diferir = false
	pal.terminarCasteo("A", cA, "token-paladin-a")
	exigir(pal.reembolsos == 1 and chat.reembolsos == 1, "reembolsos")
	exigir(cA.Estado == "Invalida" and cB.Estado == "Invalida", "estados")
	e.avanzar(e.T + CFG.Rapida)
	exigir(e.c:De("A").Estado == "Vivo" and e.c:De("B").Estado == "Vivo" and e.max == 1, "reaparición")
end)

prueba("mazmorra: anular es idempotente (una sola anulación, un solo evento)", function()
	local e = entorno()
	e.entrar("A")
	e.matar("A")
	e.T = 5
	e.reservar("A", "token-idempot-1", "Pal")
	local a1 = e.derrota({ "A" })
	local a2 = e.derrota({ "A" })
	exigir(a1.Pal == 1 and next(a2) == nil, "avisó dos veces")
	exigir(e.c:De("A").Vence == 5 + CFG.Rapida, "la segunda anulación movió el vencimiento")
end)

prueba("mazmorra: Cancelar de la caída no toca una resurrección en curso, consumida o inválida", function()
	for _, estado in { "Reviviendo", "Consumida", "Invalida", "Caido" } do
		local c = RR.Nueva("D1", "A", Vector3.zero, 0, MAZ)
		c.Estado = estado
		c.Token = "token-x-12345"
		local token = RR.Cancelar(c)
		exigir(token == nil and c.Estado == estado, `canceló una caída {estado}`)
	end
end)
