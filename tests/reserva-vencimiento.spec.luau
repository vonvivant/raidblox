--!nocheck
-- Resurrecciones reservadas antes del vencimiento (orden del 15/12 18:31,
-- §3). Crear una reserva exige la ventana abierta (`ahora < Vence`);
-- completarla vale hasta min(ReservaHasta, Vence + EsperaReservaMax) si se
-- tomó antes de `Vence`. Se prueban los bordes exactos (< contra <=).

local CV = cargar("ReplicatedStorage/Modules/CoordinadorVida")
local RV = cargar("ReplicatedStorage/Modules/ReglasVida")
local RR = cargar("ReplicatedStorage/Modules/ReglasResurreccion")
local CFG = cargar("ReplicatedStorage/Configs/ReaparicionConfig")

local VENTANA = CFG.Ventana -- 120
local ESPERA = CFG.EsperaReservaMax -- 10

-- Coordinador con cargas inmediatas (o diferidas con `diferir = true`).
local function entorno()
	local env =
		{ T = 0, personaje = {}, rapida = {}, pendientes = {}, diferir = false, llamadas = 0, enVuelo = 0, max = 0 }
	env.c = CV.Nuevo({
		Ahora = function()
			return env.T
		end,
		Lanzar = function(fn)
			local co = coroutine.create(fn)
			local ok, err = coroutine.resume(co)
			assert(ok, err)
		end,
		CargarPersonaje = function(j)
			env.llamadas += 1
			env.enVuelo += 1
			env.max = math.max(env.max, env.enVuelo)
			local nuevo = { Id = env.llamadas }
			if env.diferir then
				table.insert(env.pendientes, coroutine.running())
				coroutine.yield()
			end
			env.enVuelo -= 1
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
		Politica = function(j)
			return if env.rapida[j] then { Ventana = CFG.Rapida, Voluntaria = CFG.Rapida, Revivible = false } else nil
		end,
	}, CFG)
	function env.entrar(j)
		env.c:Registrar(j)
		env.c:PerfilListo(j)
		exigir(env.c:De(j).Estado == "Vivo", "no apareció")
	end
	function env.matar(j, extra)
		local caida = RR.Nueva(`D-{j}-{env.T}`, j, Vector3.zero, env.T, "I1")
		caida.VentanaExtra = extra or 0
		local p = env.personaje[j]
		exigir(env.c:Morir(j, p, p, caida), "no murió")
		return caida
	end
	function env.reservar(j, caida, token, ttl)
		return RV.Reservar(env.c:De(j), caida, token, "Paladin", env.T, ttl, CFG.MaxReservas)
	end
	function env.revivir(j, caida, token)
		local r = { fin = 0 }
		local ok, motivo = env.c:Revivir(j, caida, token, {
			AlTerminar = function(bien)
				r.fin += 1
				r.ok = bien
			end,
		})
		return ok, motivo, r
	end
	function env.avanzar(hasta)
		while env.T < hasta do
			env.T = math.min(hasta, env.T + 0.5)
			env.c:Pulso()
		end
	end
	return env
end

local TOKEN = "token-paladin-119"

prueba("reserva: tomada en el 119, casteo termina en el 121 -> permitida", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.avanzar(119)
	exigir(e.reservar("A", c, TOKEN, 5), "no reservó en el 119")
	e.avanzar(121) -- pasan los pulsos de 120 y 120.5: espera la reserva
	exigir(e.c:De("A").Estado == "Caido", "reapareció con la reserva vigente")
	local ok, motivo, r = e.revivir("A", c, TOKEN)
	exigir(ok, `rechazada: {motivo}`)
	exigir(r.fin == 1 and r.ok == true, "AlTerminar")
	exigir(e.c:De("A").Estado == "Vivo" and c.Estado == "Consumida", "no volvió con la resurrección")
end)

prueba("reserva: intentar reservar por primera vez en el 121 -> rechazada", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 121
	exigir(not e.reservar("A", c, TOKEN, 5), "reserva nueva después del vencimiento")
	exigir(c.Estado == "Caido" and c.Token == nil, "tocó la caída")
end)

prueba("reserva: borde exacto, en el 120 ya no se reserva y en el 119.99 sí", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = VENTANA
	exigir(not e.reservar("A", c, TOKEN, 5), "reservó en el segundo exacto del vencimiento")
	e.T = VENTANA - 0.01
	exigir(e.reservar("A", c, TOKEN, 5), "no reservó justo antes del vencimiento")
	exigir(c.ReservadaEn == VENTANA - 0.01, "ReservadaEn")
end)

prueba("reserva: tomada en el 119 con el token vencido en el 121 -> rechazada", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	exigir(e.reservar("A", c, TOKEN, 1), "reserva") -- vence en el 120
	e.T = 121
	local ok, motivo = e.revivir("A", c, TOKEN)
	exigir(not ok and motivo == "Vencida", `token vencido aceptado ({motivo})`)
	exigir(c.Estado ~= "Consumida", "consumió con el token vencido")
	e.c:Pulso()
	exigir(e.c:De("A").Estado == "Vivo" and c.Estado == "Invalida", "no reapareció por vencimiento")
end)

prueba("reserva: token vencido antes de Vence también se rechaza (y en el borde exacto)", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 50
	exigir(e.reservar("A", c, TOKEN, 3), "reserva")
	e.T = 53 -- ReservaHasta = 53: ya venció (<=)
	local ok, motivo = e.revivir("A", c, TOKEN)
	exigir(not ok and motivo == "SinReserva", `aceptó en el borde del token ({motivo})`)
end)

prueba("reserva: tomada en el 119, termina dentro del margen -> permitida", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.avanzar(119)
	exigir(e.reservar("A", c, TOKEN, 20), "reserva")
	e.avanzar(VENTANA + ESPERA - 0.5) -- 129.5
	exigir(e.c:De("A").Estado == "Caido", "no esperó la reserva")
	local ok, motivo = e.revivir("A", c, TOKEN)
	exigir(ok, `rechazada dentro del margen: {motivo}`)
	exigir(e.c:De("A").Estado == "Vivo", "no volvió")
end)

prueba("reserva: tomada en el 119, termina después del límite adicional -> rechazada", function()
	for _, cuando in { VENTANA + ESPERA, VENTANA + ESPERA + 1 } do
		local e = entorno()
		e.entrar("A")
		local c = e.matar("A")
		e.T = 119
		exigir(e.reservar("A", c, TOKEN, 60), "reserva") -- TTL más largo que la espera
		e.T = cuando
		local ok, motivo = e.revivir("A", c, TOKEN)
		exigir(not ok and motivo == "Vencida", `aceptó en {cuando}: {motivo}`)
		exigir(RV.LimiteReserva(e.c:De("A"), c, CFG) == VENTANA + ESPERA, "el TTL largo corrió el límite")
	end
end)

prueba("reserva: el pulso reaparece justo en Vence + EsperaReservaMax aunque el token dure más", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	e.reservar("A", c, TOKEN, 60)
	e.avanzar(VENTANA + ESPERA - 0.5)
	exigir(e.c:De("A").Estado == "Caido", "reapareció antes del límite")
	e.avanzar(VENTANA + ESPERA)
	exigir(e.c:De("A").Estado == "Vivo" and c.Estado == "Invalida", "no reapareció en el límite")
end)

prueba("reserva: el pulso espera solo mientras la reserva se puede completar", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	e.reservar("A", c, TOKEN, 5) -- ReservaHasta 124
	e.avanzar(123.5)
	exigir(e.c:De("A").Estado == "Caido", "no esperó")
	e.avanzar(124)
	exigir(e.c:De("A").Estado == "Vivo", "siguió esperando con el token vencido")
end)

prueba("reserva: sin reserva no se extiende nada (reaparece justo en Vence)", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.avanzar(VENTANA - 0.5)
	exigir(e.c:De("A").Estado == "Caido", "reapareció antes")
	e.avanzar(VENTANA)
	exigir(e.c:De("A").Estado == "Vivo" and c.Estado == "Invalida", "la ventana se alargó sin reserva")
end)

prueba("reserva: una reserva con ReservadaEn >= Vence nunca se extiende", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	-- Forzada a mano (la API no la permite): no habilita la espera.
	c.Estado, c.Token, c.ReservaHasta, c.ReservadaEn = "Reservado", TOKEN, 200, VENTANA
	exigir(RV.LimiteReserva(e.c:De("A"), c, CFG) == VENTANA, "límite de una reserva tardía")
	e.T = VENTANA + 1
	local ok = e.revivir("A", c, TOKEN)
	exigir(not ok, "completó una reserva tomada fuera de la ventana")
	exigir(RV.Vencida(e.c:De("A"), e.T, CFG), "la reserva tardía postergó el vencimiento")
end)

prueba("reserva: token falsificado -> rechazada, antes y durante la espera", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	e.reservar("A", c, TOKEN, 5)
	for _, t in { 119.5, 121 } do
		e.T = t
		for _, falso in { "token-falsificado", "", nil } do
			local ok = e.revivir("A", c, falso)
			exigir(not ok, `aceptó un token falso en {t}`)
		end
	end
	exigir(c.Estado == "Reservado" and c.Token == TOKEN, "el intento tocó la reserva")
end)

prueba("reserva: DeathId antiguo -> rechazada", function()
	local e = entorno()
	e.entrar("A")
	local vieja = e.matar("A")
	e.T = 10
	e.reservar("A", vieja, TOKEN, 5)
	exigir(e.c:Forzar("A"), "forzar")
	e.T = 20
	local nueva = e.matar("A")
	local ok, motivo = e.revivir("A", vieja, TOKEN)
	exigir(not ok and motivo == "OtraMuerte", `revivió con la muerte vieja ({motivo})`)
	exigir(nueva.Estado == "Caido", "tocó la muerte nueva")
	-- Y si el DeathId cambia con la operación en curso, la validación lo ve.
	local v = e.c:De("A")
	exigir(RV.Reservar(v, nueva, "token-segundo1", "P", e.T, 5, 3), "reserva nueva")
	local op = RV.TomarCarga(v, "Revivir", e.T, CFG, "token-segundo1")
	exigir(op ~= nil, "tomar carga")
	nueva.DeathId = "D-otra"
	local ch = {
		Conectado = true,
		PersonajeEsperado = true,
		Combatiente = true,
		Humanoid = true,
		HumanoidVivo = true,
		DelPersonaje = true,
		InstanciaCorrecta = true,
	}
	exigir(RV.Validar(v, op, ch) == "OtraMuerte", "validó con otro DeathId")
	exigir(not RV.Confirmar(v, op), "confirmó con otro DeathId")
end)

prueba("reserva: jugador ya reaparecido -> rechazada", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	e.reservar("A", c, TOKEN, 5)
	e.T = 120.5
	exigir(e.c:Forzar("A"), "forzar durante la espera")
	e.T = 121
	local ok = e.revivir("A", c, TOKEN)
	exigir(not ok and c.Estado == "Invalida", "revivió a alguien que ya reapareció")
	exigir(not e.reservar("A", c, "token-otro12345", 5), "reservó una muerte invalidada")
end)

prueba("reserva: jugador desconectado -> rechazada", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	e.reservar("A", c, TOKEN, 5)
	e.c:Olvidar("A")
	e.T = 121
	local ok, motivo = e.revivir("A", c, TOKEN)
	exigir(not ok and motivo == "OtraMuerte", `revivió a un desconectado ({motivo})`)
	exigir(c.Estado == "Invalida", "la caída de un desconectado sigue viva")
end)

prueba("reserva: dos resurrecciones simultáneas, una sola consume la muerte", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	exigir(e.reservar("A", c, TOKEN, 5), "reserva del Paladín")
	exigir(not RV.Reservar(e.c:De("A"), c, "token-chatarrero", "Chatarrero", e.T, 2, 3), "dos reservas a la vez")
	e.diferir = true
	e.T = 121
	local antes = e.llamadas
	local ok1, _, r1 = e.revivir("A", c, TOKEN)
	local ok2, motivo2, r2 = e.revivir("A", c, TOKEN)
	exigir(ok1 and not ok2 and motivo2 == "Ocupado", `segunda resurrección: {motivo2}`)
	exigir(e.max == 1 and e.llamadas == antes + 1, "dos cargas físicas")
	coroutine.resume(table.remove(e.pendientes, 1))
	exigir(r1.fin == 1 and r1.ok and r2.fin == 0, "resultados")
	exigir(c.Estado == "Consumida" and e.c.Metricas.ResurreccionesOk == 1, "consumida dos veces")
	local ok3 = e.revivir("A", c, TOKEN)
	exigir(not ok3, "volvió a consumir la misma muerte")
	exigir(not RR.Reservar(c, "token-tercero123", "P", e.T, 5, 3), "una caída consumida se volvió a reservar")
end)

prueba("reserva: Arena o Guerra sin resurrección -> rechazada", function()
	local e = entorno()
	e.entrar("A")
	e.rapida.A = true
	local c = e.matar("A")
	e.T = 1
	exigir(not e.reservar("A", c, TOKEN, 5), "reservó en un modo sin resurrección")
	c.Estado, c.Token, c.ReservaHasta, c.ReservadaEn = "Reservado", TOKEN, 10, 1 -- aun forzándola
	local ok = e.revivir("A", c, TOKEN)
	exigir(not ok, "revivió en un modo sin resurrección")
	e.avanzar(CFG.Rapida)
	exigir(e.c:De("A").Estado == "Vivo", "la reaparición rápida no ocurrió a los 5 s")
end)

prueba("reserva: cancelada durante el casteo -> rechazada y sin espera", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	e.reservar("A", c, TOKEN, 5)
	e.avanzar(120)
	exigir(e.c:De("A").Estado == "Caido", "no esperó la reserva")
	RR.Liberar(c, TOKEN) -- el Paladín cortó el casteo
	e.T = 121
	local ok = e.revivir("A", c, TOKEN)
	exigir(not ok, "revivió con una reserva liberada")
	e.c:Pulso()
	exigir(e.c:De("A").Estado == "Vivo", "la reserva liberada siguió postergando")
end)

prueba("reserva: Guardia de los Caídos, ventana de 150 s", function()
	local extra = CFG.ExtraMax -- 30
	local fin = VENTANA + extra
	-- Reservada en el 149, termina en el 151: permitida.
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A", extra)
	exigir(e.c:De("A").Vence == fin, "la ventana extendida no es de 150 s")
	e.avanzar(fin - 1)
	exigir(e.reservar("A", c, TOKEN, 5), "reserva en el 149")
	e.avanzar(fin + 1)
	local ok, motivo = e.revivir("A", c, TOKEN)
	exigir(ok, `rechazó en el 151: {motivo}`)
	-- Reservar en el 150: rechazada.
	local e2 = entorno()
	e2.entrar("A")
	local c2 = e2.matar("A", extra)
	e2.T = fin
	exigir(not e2.reservar("A", c2, TOKEN, 5), "reservó en el 150")
	-- Reservada en el 149, termina en el 160 o después: rechazada.
	local e3 = entorno()
	e3.entrar("A")
	local c3 = e3.matar("A", extra)
	e3.T = fin - 1
	e3.reservar("A", c3, TOKEN, 60)
	e3.T = fin + ESPERA - 0.5
	exigir(RV.Motivo(e3.c:De("A"), "Revivir", e3.T, CFG, TOKEN) == nil, "rechazó en el 159.5")
	e3.T = fin + ESPERA
	local ok3, motivo3 = e3.revivir("A", c3, TOKEN)
	exigir(not ok3 and motivo3 == "Vencida", `aceptó en el 160 ({motivo3})`)
end)

prueba("reserva: el tope de la ventana extra se respeta (no más de ExtraMax)", function()
	local e = entorno()
	e.entrar("A")
	e.matar("A", 999)
	exigir(e.c:De("A").Vence == VENTANA + CFG.ExtraMax, "la ventana superó el tope")
end)

prueba("reserva: crear y completar son autorizaciones distintas", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	e.T = 119
	e.reservar("A", c, TOKEN, 5)
	e.T = 121
	local v = e.c:De("A")
	exigir(not RV.PuedeReservar(v, c, e.T), "crear después de Vence")
	exigir(not RV.Resucitable(v, c, e.T), "Resucitable se amplió")
	exigir(RV.Motivo(v, "Revivir", e.T, CFG, TOKEN) == nil, "completar dentro de la espera")
end)

prueba("reserva: Confirmar sola rechaza una resurrección cuya caída ya no está Reviviendo", function()
	local e = entorno()
	e.entrar("A")
	local c = e.matar("A")
	local v = e.c:De("A")
	e.T = 10
	exigir(RV.Reservar(v, c, TOKEN, "P", e.T, 5, 3), "reserva")
	local op = RV.TomarCarga(v, "Revivir", e.T, CFG, TOKEN)
	exigir(op ~= nil and c.Estado == "Reviviendo", "tomar carga")
	RR.Invalidar(c) -- otra cosa la invalidó en el medio
	exigir(not RV.Confirmar(v, op), "confirmó una resurrección de una caída invalidada")
	exigir(v.Estado ~= "Vivo", "quedó vivo")
end)
