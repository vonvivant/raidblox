--!nocheck
-- ReglasVida: máquina de estados de la vida de un jugador (muerte, ventana,
-- reaparición, exclusión mutua de cargas). Ver docs/combate.md.

local RV = cargar("ReplicatedStorage/Modules/ReglasVida")
local RR = cargar("ReplicatedStorage/Modules/ReglasResurreccion")
local CFG = cargar("ReplicatedStorage/Configs/ReaparicionConfig")

local TOKEN = "token-aaaaaaaa"

local function vivo()
	local v = RV.Nueva("J")
	local op = RV.TomarCarga(v, "Primera", 0, CFG)
	exigir(op and v.Estado == "Apareciendo", "primera")
	exigir(RV.Confirmar(v, op), "confirmar primera")
	return v
end

local function caida(id, hora, extra)
	local c = RR.Nueva(id or "D1", "J", Vector3.zero, hora or 0, "I1")
	c.VentanaExtra = extra or 0
	return c
end

local OK = {
	Conectado = true,
	PersonajeEsperado = true,
	Combatiente = true,
	Humanoid = true,
	HumanoidVivo = true,
	DelPersonaje = true,
}
local function chequeo(t)
	local c = table.clone(OK)
	for k, x in t or {} do
		c[k] = x
	end
	return c
end

prueba("vida: configuración de tiempos del contrato", function()
	exigir(CFG.Ventana == 120 and CFG.ExtraMax == 30 and CFG.VoluntariaTras == 5, "tiempos")
	exigir(CFG.EsperaReservaMax > 0 and CFG.EsperaReservaMax <= 30, "espera de reserva acotada")
	exigir(CFG.Rapida == 5, "modos rápidos como el RespawnTime de antes")
end)

prueba("vida: una sola muerte por vida, con ventana y voluntaria", function()
	local v = vivo()
	local c = caida()
	exigir(RV.Morir(v, c, 10, RV.PoliticaNormal(CFG), CFG), "no anotó la muerte")
	exigir(v.Estado == "Caido" and v.Vence == 130 and v.Voluntaria == 15, `ventana {v.Vence}/{v.Voluntaria}`)
	exigir(not RV.Morir(v, caida("D2"), 11, RV.PoliticaNormal(CFG), CFG), "anotó dos muertes")
	exigir(v.Caida == c, "la segunda pisó la primera")
	exigir(RV.Resucitable(v, c, 100), "resucitable dentro de la ventana")
	exigir(not RV.Resucitable(v, c, 130), "resucitable vencida")
end)

prueba("vida: Guardia de los Caídos suma hasta 30 s (150 en total)", function()
	local v = vivo()
	exigir(RV.Morir(v, caida("D", 0, 30), 0, RV.PoliticaNormal(CFG), CFG), "muerte")
	exigir(v.Vence == 150, `con extensión vence a {v.Vence}`)
	exigir(not RV.Vencida(v, 149.9, CFG) and RV.Vencida(v, 150, CFG), "vencimiento a los 150")
	local w = vivo()
	RV.Morir(w, caida("D", 0, 500), 0, RV.PoliticaNormal(CFG), CFG)
	exigir(w.Vence == 150, "la extensión no tiene tope")
	local x = vivo()
	RV.Morir(x, caida("D", 0, 0 / 0), 0, RV.PoliticaNormal(CFG), CFG)
	exigir(x.Vence == 120, "NaN de extensión")
end)

prueba("vida: reaparición voluntaria solo caído, tras 5 s y sin rescate", function()
	local v = vivo()
	exigir(RV.Motivo(v, "Voluntaria", 0, CFG) == "Vivo", "reaparece estando vivo")
	local c = caida()
	RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
	exigir(RV.Motivo(v, "Voluntaria", 4.9, CFG) == "Pronto", "antes de 5 s")
	exigir(RR.Reservar(c, TOKEN, "Paladin", 5, 3), "reserva")
	exigir(RV.EstadoVisible(v, 5) == "Reservado", "estado visible")
	exigir(RV.Motivo(v, "Voluntaria", 6, CFG) == "Rescate", "reaparece con un rescate en curso")
	exigir(RV.Motivo(v, "Voluntaria", 8.5, CFG) == nil, "reserva vencida no bloquea")
	local op = RV.TomarCarga(v, "Voluntaria", 8.5, CFG)
	exigir(op and v.Estado == "Reapareciendo", "voluntaria")
	exigir(c.Estado == "Invalida", "se puede resucitar después de reaparecer")
	exigir(not RR.Reservar(c, "token-bbbbbbbb", "X", 9, 3), "reservó una caída de alguien que reaparece")
end)

prueba("vida: exclusión mutua — una sola carga a la vez", function()
	local v = vivo()
	local c = caida()
	RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
	RR.Reservar(c, TOKEN, "P", 10, 3)
	local op = RV.TomarCarga(v, "Revivir", 10, CFG, TOKEN)
	exigir(op and v.Estado == "Reviviendo" and c.Estado == "Reviviendo", "revivir")
	for _, tipo in { "Revivir", "Voluntaria", "Vencimiento", "Forzada", "Primera" } do
		exigir(RV.TomarCarga(v, tipo, 11, CFG, TOKEN) == nil, `{tipo} cargó encima de una resurrección`)
	end
	exigir(RV.TomarCarga(v, "Vencimiento", 200, CFG) == nil, "el vencimiento pisó una resurrección")
	-- Carga colgada: pierde el turno y su resultado queda obsoleto.
	exigir(RV.Fallar(v, op, 10 + CFG.TimeoutCarga, CFG), "no falló")
	exigir(not RV.Confirmar(v, op), "confirmó una operación fallada")
	exigir(v.Estado == "Caido" and not v.Revivible, "tras fallar")
end)

prueba("vida: la validación final mira personaje, combatiente, vida y muerte", function()
	local casos = {
		{ { Conectado = false }, "Desconectado" },
		{ { PersonajeEsperado = false }, "OtroPersonaje" },
		{ { Combatiente = false }, "SinCombatiente" },
		{ { Humanoid = false }, "SinCombatiente" },
		{ { DelPersonaje = false }, "OtroPersonaje" },
		{ { HumanoidVivo = false }, "Muerto" },
	}
	for _, caso in casos do
		local v = vivo()
		local c = caida()
		RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
		RR.Reservar(c, TOKEN, "P", 6, 3)
		local op = RV.TomarCarga(v, "Revivir", 6, CFG, TOKEN)
		exigir(RV.Validar(v, op, chequeo(caso[1])) == caso[2], `esperaba {caso[2]}`)
	end
	local v = vivo()
	local c = caida()
	RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
	RR.Reservar(c, TOKEN, "P", 6, 3)
	local op = RV.TomarCarga(v, "Revivir", 6, CFG, TOKEN)
	exigir(RV.Validar(v, op, chequeo()) == nil, "válida rechazada")
	c.DeathId = "otra"
	exigir(RV.Validar(v, op, chequeo()) == "OtraMuerte", "otra muerte aceptada (guarda del DeathId)")
end)

prueba("vida: vencimiento con reserva espera acotada", function()
	local v = vivo()
	local c = caida()
	RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
	exigir(not RV.Vencida(v, 119, CFG), "venció antes")
	RR.Reservar(c, TOKEN, "P", 118, 60) -- una reserva larga no bloquea para siempre
	exigir(not RV.Vencida(v, 121, CFG), "no esperó a la reserva")
	exigir(RV.Vencida(v, 120 + CFG.EsperaReservaMax, CFG), "la reserva bloqueó más de lo permitido")
end)

prueba("vida: modos rápidos sin resurrección y acortar", function()
	local v = vivo()
	local c = caida()
	RV.Morir(v, c, 0, { Ventana = CFG.Rapida, Voluntaria = CFG.Rapida, Revivible = false }, CFG)
	exigir(v.Vence == 5 and not v.Revivible and c.Estado == "Invalida", "política rápida")
	exigir(RV.Motivo(v, "Revivir", 1, CFG, TOKEN) ~= nil, "revive en un modo sin resurrección")
	local w = vivo()
	RV.Morir(w, caida(), 0, RV.PoliticaNormal(CFG), CFG)
	RV.Acortar(w, 10, 5)
	exigir(w.Vence == 15 and w.Voluntaria <= 15, "acortar")
	RV.Acortar(w, 10, 0 / 0)
	exigir(w.Vence == 15, "NaN")
end)

prueba("vida: forzada y aparición externa", function()
	local v = vivo()
	local op = RV.TomarCarga(v, "Forzada", 0, CFG)
	exigir(op and v.Estado == "Reapareciendo", "forzada estando vivo (admin/anticheat)")
	exigir(RV.TomarCarga(v, "Forzada", 1, CFG) == nil, "dos forzadas a la vez")
	exigir(not RV.AparicionExterna(v, true, 0, CFG), "una aparición ajena pisó la carga")
	exigir(RV.Confirmar(v, op) and v.Estado == "Vivo", "confirmar forzada")
	local w = RV.Nueva("J")
	exigir(RV.AparicionExterna(w, true, 0, CFG) and w.Estado == "Vivo", "aparición externa sin carga")
	-- Llegó ya muerto: nunca «Vivo» con el cuerpo muerto (no vencería nunca).
	local x = RV.Nueva("J")
	exigir(RV.AparicionExterna(x, false, 10, CFG) and x.Estado == "Caido", "aparición externa muerta")
	exigir(x.Vence == 10 + CFG.Recuperacion and not x.Revivible, "recuperación")
end)

prueba("vida: primera aparición fallida reintenta", function()
	local v = RV.Nueva("J")
	local op = RV.TomarCarga(v, "Primera", 0, CFG)
	exigir(RV.TomarCarga(v, "Primera", 0, CFG) == nil, "dos primeras apariciones")
	RV.Fallar(v, op, 1, CFG)
	exigir(v.Estado == "SinPersonaje" and v.Reintento == 1 + CFG.Recuperacion, "reintento")
end)

prueba("vida: una operación vieja no confirma aunque llegue después", function()
	local v = vivo()
	local vieja = RV.TomarCarga(v, "Forzada", 0, CFG)
	RV.Fallar(v, vieja, CFG.TimeoutCarga, CFG)
	local nueva = RV.TomarCarga(v, "Forzada", CFG.TimeoutCarga, CFG)
	exigir(nueva and nueva.Id ~= vieja.Id, "generación")
	exigir(not RV.Confirmar(v, vieja), "confirmó la operación vieja")
	exigir(v.Estado == "Reapareciendo" and v.Carga == nueva, "la vieja pisó a la nueva")
	exigir(not RV.Fallar(v, vieja, 99, CFG) and v.Carga == nueva, "la vieja soltó el permiso de la nueva")
end)

-- Orden del 15/12, §5: transiciones explícitas y muerte atada a su vida.
prueba("vida: tabla de transiciones — solo las permitidas", function()
	local T = RV.Transiciones
	local estados = { "SinPersonaje", "Apareciendo", "Vivo", "Caido", "Reviviendo", "Reapareciendo" }
	local imposibles = {
		{ "SinPersonaje", "Reviviendo" },
		{ "Apareciendo", "Caido" },
		{ "Apareciendo", "Reviviendo" },
		{ "Vivo", "Reviviendo" },
		{ "Vivo", "Apareciendo" },
		{ "Reviviendo", "Reapareciendo" },
		{ "Reapareciendo", "Reviviendo" },
		{ "Caido", "Apareciendo" },
	}
	for _, par in imposibles do
		exigir(not RV.TransicionValida(par[1], par[2]), `{par[1]} → {par[2]} permitida`)
	end
	for _, e in estados do
		exigir(T[e] ~= nil, `{e} sin transiciones`)
	end
	exigir(not RV.TransicionValida("Inventado", "Vivo"), "estado inventado")
	-- Un revive desde un vivo es imposible aunque haya token.
	local v = vivo()
	exigir(RV.TomarCarga(v, "Revivir", 0, CFG, TOKEN) == nil, "revivió a un vivo")
end)

prueba("vida: la muerte queda atada a la generación de la vida que murió", function()
	local v = vivo()
	local c = caida()
	RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
	exigir(c.Generacion == v.Generacion, "generación de la muerte")
	RR.Reservar(c, TOKEN, "P", 6, 3)
	local op = RV.TomarCarga(v, "Revivir", 6, CFG, TOKEN)
	exigir(op.GeneracionMuerte == c.Generacion and op.DeathId == c.DeathId, "operación sin la muerte")
	c.Generacion += 1 -- otra vida
	exigir(RV.Validar(v, op, chequeo()) == "OtraMuerte", "otra generación aceptada")
end)

prueba("vida: validación final rechaza otra instancia y una física competidora", function()
	for _, caso in { { { InstanciaCorrecta = false }, "OtraInstancia" }, { { SinCompetidora = false }, "Competidora" } } do
		local v = vivo()
		local c = caida()
		RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
		RR.Reservar(c, TOKEN, "P", 6, 3)
		local op = RV.TomarCarga(v, "Revivir", 6, CFG, TOKEN)
		exigir(RV.Validar(v, op, chequeo(caso[1])) == caso[2], `esperaba {caso[2]}`)
	end
	-- La instancia solo importa para revivir: una reaparición vuelve al spawn.
	local v = vivo()
	RV.Morir(v, caida(), 0, RV.PoliticaNormal(CFG), CFG)
	local op = RV.TomarCarga(v, "Voluntaria", 6, CFG)
	exigir(RV.Validar(v, op, chequeo({ InstanciaCorrecta = false })) == nil, "reaparición atada a la instancia")
end)

prueba("vida: idempotencia — confirmar, fallar y consumir dos veces no duplican", function()
	local v = vivo()
	local c = caida()
	RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
	RR.Reservar(c, TOKEN, "P", 6, 3)
	local op = RV.TomarCarga(v, "Revivir", 6, CFG, TOKEN)
	exigir(RV.Confirmar(v, op), "confirmar")
	exigir(not RV.Confirmar(v, op), "confirmó dos veces")
	exigir(not RV.Fallar(v, op, 7, CFG) and v.Estado == "Vivo", "falló algo confirmado")
	exigir(c.Estado == "Consumida" and not RR.Reservar(c, TOKEN, "P", 8, 3), "una caída consumida volvió")
	RR.Invalidar(c)
	exigir(c.Estado == "Consumida", "una consumida pasó a inválida")
	-- Una muerte vieja no reemplaza a una nueva.
	local nueva = caida("D2", 9)
	RV.Morir(v, nueva, 9, RV.PoliticaNormal(CFG), CFG)
	exigir(not RV.Morir(v, c, 10, RV.PoliticaNormal(CFG), CFG) and v.Caida == nueva, "la muerte vieja pisó a la nueva")
end)

prueba("vida: cancelar una reserva dos veces no cambia nada", function()
	local v = vivo()
	local c = caida()
	RV.Morir(v, c, 0, RV.PoliticaNormal(CFG), CFG)
	RR.Reservar(c, TOKEN, "P", 6, 3)
	RR.Liberar(c, TOKEN)
	RR.Liberar(c, TOKEN)
	exigir(c.Estado == "Caido" and c.Reservas == 1, "liberar dos veces")
end)

prueba("vida: el motivo de revivir rechaza a un vivo (capa propia, además de las transiciones)", function()
	local v = vivo()
	local c = caida()
	v.Caida = c -- aun con una caída vieja colgada
	v.Revivible = true
	RR.Reservar(c, TOKEN, "P", 0, 5)
	exigir(RV.Motivo(v, "Revivir", 1, CFG, TOKEN) == "NoCaido", "el motivo aceptó revivir a un vivo")
end)
