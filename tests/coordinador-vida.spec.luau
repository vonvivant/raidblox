--!nocheck
-- CoordinadorVida: pruebas de integración con un planificador falso. Cada
-- LoadCharacterAsync «cede el hilo» y la prueba decide cuándo vuelve y con
-- qué resultado, así se reproducen las carreras (dos reanimadores, revive y
-- reaparición, desconexión a mitad de carga). Lo que necesita física,
-- cámara o red real queda en el guion de Studio (docs/combate.md).

local CV = cargar("ReplicatedStorage/Modules/CoordinadorVida")
local RV = cargar("ReplicatedStorage/Modules/ReglasVida")
local RR = cargar("ReplicatedStorage/Modules/ReglasResurreccion")
local CFG = cargar("ReplicatedStorage/Configs/ReaparicionConfig")

local function entorno()
	local env = {
		T = 0,
		pendientes = {},
		enVuelo = {},
		maxEnVuelo = 0,
		llamadas = 0,
		personaje = {},
		politica = nil,
		ajustar = nil,
		resultados = {},
	}
	env.deps = {
		Ahora = function()
			return env.T
		end,
		Lanzar = function(fn)
			local co = coroutine.create(fn)
			local ok, err = coroutine.resume(co)
			assert(ok, err)
		end,
		CargarPersonaje = function(j)
			env.enVuelo[j] = (env.enVuelo[j] or 0) + 1
			env.maxEnVuelo = math.max(env.maxEnVuelo, env.enVuelo[j])
			env.llamadas += 1
			local nuevo = { Id = env.llamadas, Jugador = j }
			table.insert(env.pendientes, { co = coroutine.running(), j = j })
			local ok = coroutine.yield()
			env.enVuelo[j] -= 1
			if ok then
				env.personaje[j] = nuevo
				return true, nuevo
			end
			return false, nil
		end,
		Comprobar = function(j, personaje, _limite)
			local ch = {
				Conectado = true,
				PersonajeEsperado = env.personaje[j] == personaje,
				Combatiente = true,
				Humanoid = true,
				HumanoidVivo = true,
				DelPersonaje = true,
			}
			if env.ajustar then
				env.ajustar(ch, j)
			end
			return ch
		end,
		Publicar = function() end,
		Politica = function()
			return env.politica
		end,
	}
	env.c = CV.Nuevo(env.deps, CFG)
	-- Devuelve las cargas pendientes (en orden), con éxito o error.
	function env.resolver(ok)
		local ps = env.pendientes
		env.pendientes = {}
		for _, p in ps do
			local bien, err = coroutine.resume(p.co, ok ~= false)
			assert(bien, err)
		end
	end
	-- Registra y hace aparecer a un jugador.
	function env.entrar(j)
		env.c:Registrar(j)
		env.c:PerfilListo(j)
		env.resolver(true)
		exigir(env.c:De(j).Estado == "Vivo", `{j} no apareció`)
	end
	env.n = 0
	function env.matar(j, extra)
		env.n += 1
		local caida = RR.Nueva(`D{env.n}`, j, Vector3.zero, env.T, "I1")
		caida.VentanaExtra = extra or 0
		local p = env.personaje[j]
		exigir(env.c:Morir(j, p, p, caida), `{j} no murió`)
		return caida
	end
	-- Opciones que cuentan resultados por operación.
	function env.op(nombre)
		local r = { fin = 0, ok = nil, restaurado = 0 }
		env.resultados[nombre] = r
		return {
			Restaurar = function()
				r.restaurado += 1
			end,
			AlTerminar = function(ok, motivo)
				r.fin += 1
				r.ok = ok
				r.motivo = motivo
			end,
		},
			r
	end
	return env
end

local TA, TB = "token-paladin1", "token-chatarr1"

-- 1
prueba("coordinador 1: primera aparición una sola vez aunque se dispare dos veces", function()
	local e = entorno()
	e.c:Registrar("C")
	exigir(e.c:De("C").Estado == "SinPersonaje", "inicial")
	e.c:PerfilListo("C")
	e.c:PerfilListo("C") -- PerfilCargado + jugador ya cargado
	exigir(e.llamadas == 1, `{e.llamadas} cargas`)
	e.resolver(true)
	exigir(e.c:De("C").Estado == "Vivo", "no quedó vivo")
	exigir(not e.c:PerfilListo("C") and e.llamadas == 1, "reapareció al recargar el perfil")
	-- Falla la primera: reintenta, nunca queda sin personaje.
	local f = entorno()
	f.c:Registrar("D")
	f.c:PerfilListo("D")
	f.resolver(false)
	exigir(f.c:De("D").Estado == "SinPersonaje", "tras fallar")
	f.T = CFG.Recuperacion
	f.c:Pulso()
	f.resolver(true)
	exigir(f.c:De("D").Estado == "Vivo", "no reintentó la primera aparición")
end)

-- 2, 3, 4
prueba("coordinador 2-4: muerte normal, ambiental y reset anotan una sola caída", function()
	local e = entorno()
	e.entrar("C")
	local viejo = e.personaje.C
	local c = e.matar("C")
	local otra = RR.Nueva("DX", "C", Vector3.zero, 0, "I1")
	exigir(not e.c:Morir("C", viejo, viejo, otra), "Humanoid.Died + Murio anotaron dos")
	exigir(e.c:De("C").Caida == c, "la segunda pisó la primera")
	-- Evento tardío de un personaje anterior.
	e.T = 5
	e.c:Voluntaria("C")
	e.resolver(true)
	exigir(not e.c:Morir("C", viejo, e.personaje.C, otra), "una muerte del personaje anterior mató al nuevo")
	exigir(e.c:De("C").Estado == "Vivo", "estado")
	-- Reset: es una muerte más; no esquiva los 5 s.
	e.matar("C")
	local ok, motivo = e.c:Voluntaria("C")
	exigir(not ok and motivo == "Pronto", "el reset esquivó la espera")
end)

-- 5, 6
prueba("coordinador 5-6: reaparecer ahora tras 5 s, nunca antes", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	e.T = 4.9
	exigir(select(2, e.c:Voluntaria("C")) == "Pronto", "antes de 5 s")
	e.T = 5
	exigir(e.c:Voluntaria("C"), "después de 5 s")
	exigir(c.Estado == "Invalida" and not RR.Reservar(c, TA, "P", 5, 3), "se puede resucitar tras reaparecer")
	e.resolver(true)
	exigir(e.c:De("C").Estado == "Vivo" and e.llamadas == 2, "reapareció")
end)

-- 7, 8
prueba("coordinador 7-8: vencimiento a los 120 y a los 150 con la Guardia", function()
	local e = entorno()
	e.entrar("C")
	e.entrar("G")
	e.matar("C")
	e.matar("G", 30)
	e.T = 119.9
	e.c:Pulso()
	exigir(#e.pendientes == 0, "venció antes de 120")
	e.T = 120
	e.c:Pulso()
	exigir(#e.pendientes == 1 and e.c:De("C").Estado == "Reapareciendo", "no reapareció a los 120")
	e.resolver(true)
	e.T = 149.9
	e.c:Pulso()
	exigir(#e.pendientes == 0 and e.c:De("G").Estado == "Caido", "la Guardia no extendió")
	e.T = 150
	e.c:Pulso()
	e.resolver(true)
	exigir(e.c:De("G").Estado == "Vivo", "no reapareció a los 150")
end)

-- 9, 22, 23
prueba("coordinador 9, 22, 23: resurrección individual, resultado y restauración una vez", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	e.T = 10
	exigir(RR.Reservar(c, TA, "Paladin", 10, 5), "reserva")
	local opts, r = e.op("revive")
	exigir(e.c:Revivir("C", c, TA, opts), "no arrancó")
	exigir(e.c:De("C").Estado == "Reviviendo" and c.Estado == "Reviviendo", "estado")
	e.resolver(true)
	exigir(r.fin == 1 and r.ok == true and r.restaurado == 1, `fin {r.fin} restaurado {r.restaurado}`)
	exigir(c.Estado == "Consumida" and e.c:De("C").Estado == "Vivo", "no se consumió")
	exigir(not e.c:Revivir("C", c, TA, e.op("otra")), "revivió dos veces la misma muerte")
	exigir(e.llamadas == 2, "cargas de más")
end)

-- 10, 11
prueba("coordinador 10-11: masiva completa y parcial", function()
	local e = entorno()
	local rs = {}
	for _, j in { "A", "B", "C", "D" } do
		e.entrar(j)
	end
	for i, j in { "A", "B", "C", "D" } do
		local c = e.matar(j)
		RR.Reservar(c, `token-masiva{i}x`, "Paladin", 0, 5)
		local opts, r = e.op(j)
		exigir(e.c:Revivir(j, c, `token-masiva{i}x`, opts), `{j} no arrancó`)
		rs[j] = r
	end
	-- La carga de B falla; las demás funcionan.
	local ps = e.pendientes
	e.pendientes = {}
	for _, p in ps do
		coroutine.resume(p.co, p.j ~= "B")
	end
	local exitos = 0
	for j, r in rs do
		exigir(r.fin == 1, `{j}: {r.fin} resultados`)
		if r.ok then
			exitos += 1
		end
	end
	exigir(exitos == 3 and rs.B.ok == false, "parcial")
	exigir(e.c:De("B").Estado == "Caido" and not e.c:De("B").Revivible, "B tras el fallo")
	e.T = CFG.Recuperacion
	e.c:Pulso()
	e.resolver(true)
	exigir(e.c:De("B").Estado == "Vivo", "B quedó muerto tras el fallo")
end)

-- 12, 13
prueba("coordinador 12-13: dos Paladines, Paladín y Chatarrero sobre la misma muerte", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	exigir(RR.Reservar(c, TA, "Paladin1", 0, 5), "reserva A")
	exigir(not RR.Reservar(c, TB, "Chatarrero", 0, 5), "dos reservas")
	exigir(not e.c:Revivir("C", c, TB, e.op("B")), "revivió sin reserva")
	exigir(e.c:Revivir("C", c, TA, e.op("A")), "A no arrancó")
	exigir(not e.c:Revivir("C", c, TA, e.op("A2")), "A arrancó dos veces")
	e.resolver(true)
	exigir(e.maxEnVuelo == 1 and e.llamadas == 2, "dos cargas")
	exigir(not RR.Reservar(c, TB, "Chatarrero", 1, 5), "reservó una muerte consumida")
end)

-- 14
prueba("coordinador 14: reaparición y resurrección simultáneas nunca cargan dos veces", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	e.T = 118
	RR.Reservar(c, TA, "P", 118, 5)
	exigir(select(2, e.c:Voluntaria("C")) == "Rescate", "reapareció con rescate reservado")
	exigir(e.c:Revivir("C", c, TA, e.op("rev")), "revive")
	exigir(select(2, e.c:Voluntaria("C")) == "Ocupado", "reapareció durante la resurrección")
	e.T = 130 -- venció la ventana (120) con la carga todavía vigente
	e.c:Pulso() -- vence durante la resurrección
	exigir(select(2, e.c:Forzar("C")) == "Ocupado", "forzada durante la resurrección")
	exigir(#e.pendientes == 1, "otra carga empezó")
	e.resolver(true)
	exigir(e.maxEnVuelo == 1 and e.resultados.rev.ok, "resultado")
end)

-- 15, 26
prueba("coordinador 15/26: desconexión o teleport durante la resurrección", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	RR.Reservar(c, TA, "P", 0, 5)
	local opts, r = e.op("rev")
	e.c:Revivir("C", c, TA, opts)
	e.c:Olvidar("C") -- PlayerRemoving (desconexión o TeleportAsync)
	e.resolver(true)
	exigir(r.fin == 1 and r.ok == false and r.motivo == "Obsoleta", "resultado de un jugador que se fue")
	exigir(r.restaurado == 0, "restauró a alguien que se fue")
	exigir(c.Estado == "Invalida" and e.c:De("C") == nil, "quedó estado")
end)

-- 16
prueba("coordinador 16: LoadCharacterAsync falla", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	e.T = 20
	RR.Reservar(c, TA, "P", 20, 5)
	local opts, r = e.op("rev")
	e.c:Revivir("C", c, TA, opts)
	e.resolver(false)
	local v = e.c:De("C")
	exigir(r.fin == 1 and r.ok == false and r.motivo == "Carga", "resultado")
	exigir(v.Estado == "Caido" and v.Carga == nil and v.Vence == 20 + CFG.Recuperacion, "mutex o recuperación")
	exigir(not RR.Reservar(c, TB, "X", 21, 5), "la muerte quedó resucitable tras un fallo")
	e.T = 20 + CFG.Recuperacion
	e.c:Pulso()
	e.resolver(true)
	exigir(v.Estado == "Vivo", "no se recuperó")
end)

-- 17, 18
prueba("coordinador 17-18: combatiente tarde o muerto no confirman", function()
	for _, caso in
		{ { "Combatiente", "SinCombatiente" }, { "HumanoidVivo", "Muerto" }, { "DelPersonaje", "OtroPersonaje" } }
	do
		local e = entorno()
		e.entrar("C")
		local c = e.matar("C")
		RR.Reservar(c, TA, "P", 0, 5)
		local opts, r = e.op("rev")
		e.c:Revivir("C", c, TA, opts)
		e.ajustar = function(ch)
			ch[caso[1]] = false
		end
		e.resolver(true)
		exigir(r.ok == false and r.motivo == caso[2] and r.restaurado == 0, `{caso[1]}: {r.motivo}`)
		exigir(c.Estado ~= "Consumida", "consumió la muerte sin revivir")
		-- El registro tardío llega después: cuenta como aparición, sin carga.
		exigir(e.c:AparicionExterna("C", true) and e.c:De("C").Estado == "Vivo", "registro tardío")
	end
end)

-- 19, 20, 21
prueba("coordinador 19-21: DeathId viejo, reserva vencida, cancelación", function()
	local e = entorno()
	e.entrar("C")
	local vieja = e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.resolver(true)
	local nueva = e.matar("C")
	exigir(not RR.Reservar(vieja, TA, "P", 6, 5), "reservó una muerte anterior")
	exigir(not e.c:Revivir("C", vieja, TA, e.op("v")), "revivió una muerte anterior")
	-- Reserva vencida.
	RR.Reservar(nueva, TA, "P", 6, 2)
	e.T = 9
	exigir(not e.c:Revivir("C", nueva, TA, e.op("vencida")), "revivió con la reserva vencida")
	exigir(RR.Reservar(nueva, TB, "Chatarrero", 9, 2), "no se pudo retomar")
	-- Cancelación durante el casteo: vuelve a estar libre.
	RR.Liberar(nueva, TB)
	exigir(RV.EstadoVisible(e.c:De("C"), 9) == "Caido", "rescate colgado")
	e.T = 10
	exigir(e.c:Voluntaria("C"), "no pudo reaparecer tras la cancelación")
end)

-- 29, 30
prueba("coordinador 29-30: cinco pedidos de reaparición y repetir uno consumido", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 6
	local aceptados = 0
	for _ = 1, 5 do
		if e.c:Voluntaria("C") then
			aceptados += 1
		end
	end
	exigir(aceptados == 1 and #e.pendientes == 1, `{aceptados} aceptados`)
	e.resolver(true)
	exigir(e.maxEnVuelo == 1, "cargas en paralelo")
	exigir(select(2, e.c:Voluntaria("C")) == "Vivo", "repitió una reaparición consumida")
	exigir(e.llamadas == 2, "cargas de más")
end)

prueba("coordinador: carga colgada pierde el turno, avisa una vez y no se pisa", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	RR.Reservar(c, TA, "P", 0, 5)
	local opts, r = e.op("colgada")
	e.c:Revivir("C", c, TA, opts)
	local colgada = e.pendientes[1]
	e.pendientes = {}
	e.T = CFG.TimeoutCarga + 1
	e.c:Pulso() -- falla la colgada: quien la pidió se entera ya (reembolso)
	exigir(r.fin == 1 and r.ok == false and r.motivo == "Tiempo", `resultado {r.motivo}`)
	exigir(e.c:De("C").Estado == "Caido", "quedó colgado")
	e.T += CFG.Recuperacion
	e.c:Pulso()
	exigir(#e.pendientes == 0, "otra LoadCharacterAsync con la anterior todavía en vuelo")
	coroutine.resume(colgada.co, true) -- vuelve tarde la vieja
	exigir(r.fin == 1 and r.restaurado == 0, "la vieja actuó al volver")
	exigir(e.c:De("C").Estado == "Caido", "la vieja confirmó tarde")
	e.c:Pulso()
	e.resolver(true)
	exigir(e.c:De("C").Estado == "Vivo" and e.maxEnVuelo == 1, "no se recuperó")
end)

prueba("coordinador: una carga que no vuelve nunca no deja atrapado al jugador", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.T = 5
	e.c:Voluntaria("C")
	e.pendientes = {} -- nunca vuelve
	e.T = 5 + CFG.TimeoutCarga * 2 + 0.1
	e.c:Pulso() -- falla por tiempo
	e.T += CFG.Recuperacion
	e.c:Pulso() -- pasado el techo, se permite otra carga
	e.resolver(true)
	exigir(e.c:De("C").Estado == "Vivo", "quedó atrapado")
end)

prueba("coordinador: forzar sin perfil cargado no da personaje", function()
	local e = entorno()
	e.c:Registrar("C")
	local ok, motivo = e.c:Forzar("C")
	exigir(not ok and motivo == "SinPerfil" and e.llamadas == 0, "personaje sin perfil")
	e.c:PerfilListo("C")
	e.resolver(true)
	exigir(e.c:De("C").Estado == "Vivo", "primera aparición")
end)

prueba("coordinador: desconexión con la carga en curso avisa enseguida, una vez", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	RR.Reservar(c, TA, "P", 0, 5)
	local opts, r = e.op("rev")
	e.c:Revivir("C", c, TA, opts)
	e.c:Olvidar("C")
	exigir(r.fin == 1 and r.ok == false, "no avisó al salir")
	e.resolver(true)
	exigir(r.fin == 1 and r.restaurado == 0, "avisó dos veces o restauró")
end)

prueba("coordinador: tope de reservas por muerte", function()
	local e = entorno()
	e.entrar("C")
	local c = e.matar("C")
	for i = 1, CFG.MaxReservas do
		local tk = `token-griefer{i}`
		exigir(RR.Reservar(c, tk, "P", i * 10, 5, CFG.MaxReservas), `reserva {i}`)
		RR.Liberar(c, tk)
	end
	exigir(not RR.Reservar(c, "token-griefer9", "P", 50, 5, CFG.MaxReservas), "retiene con reservas infinitas")
	e.T = 50
	exigir(e.c:Voluntaria("C"), "bloqueado tras el tope")
end)

prueba("coordinador: modos rápidos (Arena, Guerra) sin resurrección", function()
	local e = entorno()
	e.politica = { Ventana = CFG.Rapida, Voluntaria = CFG.Rapida, Revivible = false }
	e.entrar("C")
	local c = e.matar("C")
	exigir(not RR.Reservar(c, TA, "P", 0, 5), "resucitable en la Arena")
	e.T = CFG.Rapida
	e.c:Pulso()
	e.resolver(true)
	exigir(e.c:De("C").Estado == "Vivo", "no reapareció a los 5 s")
end)

prueba("coordinador: acortar (mazmorra caída entera) y forzar estando vivo", function()
	local e = entorno()
	e.entrar("C")
	e.matar("C")
	e.c:Acortar("C", 5)
	e.T = 5
	e.c:Pulso()
	e.resolver(true)
	exigir(e.c:De("C").Estado == "Vivo", "no acortó")
	exigir(e.c:Forzar("C"), "forzar vivo (admin, anticheat)")
	exigir(not e.c:Forzar("C"), "dos forzadas")
	e.resolver(true)
	exigir(e.maxEnVuelo == 1, "cargas en paralelo")
end)
