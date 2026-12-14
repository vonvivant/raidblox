--!nocheck
-- Resurrecciones compartidas (ReglasResurreccion): DeathId, ventana,
-- reservas exclusivas, un solo revive por caída y nunca a alguien vivo.
-- El reemplazo real del personaje (LoadCharacterAsync) se prueba en Studio.

local R = cargar("ReplicatedStorage/Modules/ReglasResurreccion")

local function ctx(t)
	local c = { Conectado = true, Vivo = false, MismaInstancia = true, Distancia = 5, Radio = 30, Permitido = true }
	for k, v in t or {} do
		c[k] = v
	end
	return c
end

local TOKEN_A = "token-aaaaaaaa"
local TOKEN_B = "token-bbbbbbbb"

prueba("resurrección: elegibilidad (vivo, desconectado, instancia, ventana, distancia, Party)", function()
	local c = R.Nueva("D1", "Jugador", Vector3.zero, 100, "Inst1")
	exigir(R.Elegible(c, 110, 120, ctx()) == nil, "caída válida rechazada")
	local malos = {
		{ ctx({ Vivo = true }), "revive a un vivo" },
		{ ctx({ Conectado = false }), "revive a un desconectado" },
		{ ctx({ MismaInstancia = false }), "revive entre instancias" },
		{ ctx({ Distancia = 31 }), "revive lejos" },
		{ ctx({ Distancia = 0 / 0 }), "distancia NaN" },
		{ ctx({ Permitido = false }), "revive fuera de Party, a un rival o en un encuentro que no deja" },
	}
	for _, m in malos do
		exigir(R.Elegible(c, 110, 120, m[1]) ~= nil, m[2])
	end
	exigir(R.Elegible(c, 221, 120, ctx()) ~= nil, "ventana vencida")
	c.VentanaExtra = 30
	exigir(R.Elegible(c, 221, 120, ctx()) == nil, "la Guardia de los Caídos no extendió la ventana")
end)

prueba("resurrección: la misma muerte no se revive dos veces", function()
	local c = R.Nueva("D2", "J", Vector3.zero, 0, nil)
	exigir(R.Reservar(c, TOKEN_A, "Paladin1", 1, 5), "reserva")
	exigir(not R.Reservar(c, TOKEN_B, "Chatarrero", 2, 5), "dos reanimadores a la vez")
	exigir(R.Elegible(c, 2, 120, ctx()) ~= nil, "se ve como libre estando reservada")
	exigir(not R.Iniciar(c, TOKEN_B, 2), "inició con token ajeno")
	exigir(R.Iniciar(c, TOKEN_A, 2), "no inició con su token")
	exigir(not R.Iniciar(c, TOKEN_A, 2), "inició dos veces")
	R.Consumir(c)
	exigir(
		R.Elegible(c, 3, 120, ctx()) ~= nil and not R.Reservar(c, TOKEN_B, "X", 3, 5),
		"revivió una muerte consumida"
	)
end)

prueba("resurrección: reserva vencida o liberada se puede retomar; liberar exige token", function()
	local c = R.Nueva("D3", "J", Vector3.zero, 0, nil)
	exigir(R.Reservar(c, TOKEN_A, "P1", 0, 2), "reserva")
	R.Liberar(c, TOKEN_B)
	exigir(c.Estado == "Reservado", "liberó con token ajeno")
	exigir(not R.Iniciar(c, TOKEN_A, 3), "inició con la reserva vencida")
	exigir(R.Reservar(c, TOKEN_B, "P2", 3, 2), "no retomó una reserva vencida")
	R.Liberar(c, TOKEN_B)
	exigir(c.Estado == "Caido" and R.Reservar(c, TOKEN_A, "P1", 4, 2), "no se pudo retomar tras liberar")
	exigir(not R.Reservar(R.Nueva("D4", "J", Vector3.zero, 0, nil), "corto", "P", 0, 2), "token corto")
end)

prueba("resurrección: una caída invalidada (reapareció solo, salió) no autoriza nada", function()
	local c = R.Nueva("D5", "J", Vector3.zero, 0, nil)
	R.Invalidar(c)
	exigir(R.Elegible(c, 1, 120, ctx()) ~= nil, "invalidada elegible")
	exigir(not R.Reservar(c, TOKEN_A, "P", 1, 5), "reservó una invalidada")
end)

prueba("resurrección: vida al volver con Fe y tope", function()
	exigir(R.VidaAlVolver(0.4, 0.1, 0, 0.6) == 0.4, "base")
	exigir(math.abs(R.VidaAlVolver(0.4, 0.1, 2, 0.6) - 0.6) < 1e-9, "con Fe")
	exigir(R.VidaAlVolver(0.4, 0.1, 50, 0.6) == 0.6, "tope")
	exigir(R.VidaAlVolver(0.4, 0.1, 0 / 0, 0.6) == 0.4, "NaN")
end)
