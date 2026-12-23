--!nocheck
-- Mago Elemental: la máquina de estados de la consagración (oferta con token
-- de un solo uso, vencimiento, generación, exclusión por jugador). Lo que la
-- envuelve en el servidor (ProximityPrompt, distancia real, visión, combate,
-- perfil) lo fijan los contratos estáticos y el guion de Studio.

local R = cargar("ReplicatedStorage/Modules/ReglasElementales")

local TOKEN = "0123456789abcdef"

local function estado(e, g)
	return R.Sanear({ Elemento = e, Generacion = g or 0 })
end

prueba("consagración: transiciones permitidas y prohibidas", function()
	local ok = {
		{ "Idle", "Validating" },
		{ "Validating", "Consecrating" },
		{ "Consecrating", "Committing" },
		{ "Committing", "Completed" },
		{ "Consecrating", "Cancelled" },
		{ "Committing", "Failed" },
	}
	for _, t in ok do
		exigir(R.PuedePasar(t[1], t[2]), `{t[1]} → {t[2]}`)
	end
	local mal = {
		{ "Idle", "Completed" },
		{ "Consecrating", "Completed" },
		{ "Completed", "Committing" },
		{ "Cancelled", "Consecrating" },
		{ "Failed", "Completed" },
		{ "Committing", "Cancelled" },
	}
	for _, t in mal do
		exigir(not R.PuedePasar(t[1], t[2]), `permitió {t[1]} → {t[2]}`)
	end
end)

prueba("oferta: abre una por jugador, rechaza el mismo elemento y tokens cortos", function()
	local s = estado("FIRE", 2)
	local p = R.Ofrecer(nil, s, "TEMPLE_AIR", "AIR", TOKEN, 100)
	exigir(p and p.Fase == "Consecrating" and p.Elemento == "AIR" and p.Generacion == 2, "oferta")
	exigir(p.Hasta == 100 + R.DuracionOferta, "vencimiento")
	local otra, m = R.Ofrecer(p, s, "TEMPLE_EARTH", "EARTH", TOKEN .. "x", 101)
	exigir(otra == nil and m ~= nil, "abrió dos consagraciones a la vez")
	-- Vencida, ya no bloquea.
	exigir(
		R.Ofrecer(p, s, "TEMPLE_EARTH", "EARTH", TOKEN .. "y", 100 + R.DuracionOferta + 1) ~= nil,
		"una oferta vencida bloqueó"
	)
	exigir(R.Ofrecer(nil, s, "TEMPLE_FIRE", "FIRE", TOKEN, 100) == nil, "reconsagró al mismo elemento")
	exigir(R.Ofrecer(nil, s, "TEMPLE_X", "ICE", TOKEN, 100) == nil, "elemento inventado")
	exigir(R.Ofrecer(nil, s, "TEMPLE_AIR", "AIR", "corto", 100) == nil, "token corto")
end)

prueba("confirmar: solo el token de la oferta, una sola vez", function()
	local s = estado(nil, 0)
	local p = R.Ofrecer(nil, s, "TEMPLE_FIRE", "FIRE", TOKEN, 10)
	exigir(R.Confirmar(p, "otro-token-falso", s, 11) ~= nil, "aceptó un token falso")
	exigir(R.Confirmar(p, 12345, s, 11) ~= nil, "aceptó un token no string")
	exigir(R.Confirmar(nil, TOKEN, s, 11) ~= nil, "confirmó sin oferta")
	exigir(R.Confirmar(p, TOKEN, s, 11) == nil and p.Fase == "Committing", "la buena no pasó")
	-- Repetir (doble clic, paquete duplicado) no vuelve a confirmar.
	exigir(R.Confirmar(p, TOKEN, s, 11) ~= nil, "confirmó dos veces")
	exigir(R.Ocupado(p, 9999), "un commit en curso tiene que bloquear otro")
end)

prueba("confirmar: vencida o con la generación cambiada, no", function()
	local s = estado("FIRE", 4)
	local p = R.Ofrecer(nil, s, "TEMPLE_AIR", "AIR", TOKEN, 0)
	exigir(R.Confirmar(p, TOKEN, s, R.DuracionOferta + 0.5) ~= nil and p.Fase == "Cancelled", "aceptó vencida")
	local q = R.Ofrecer(nil, s, "TEMPLE_AIR", "AIR", TOKEN, 0)
	-- Otra consagración (otro servidor, otra pestaña) cambió la generación.
	exigir(R.Confirmar(q, TOKEN, estado("EARTH", 5), 1) ~= nil and q.Fase == "Failed", "aceptó con otra generación")
end)

prueba("consagración: el commit cambia solo elemento y generación (nada más se reinicia)", function()
	local s = estado("FIRE", 7)
	local p = R.Ofrecer(nil, s, "TEMPLE_AIR", "AIR", TOKEN, 0)
	exigir(R.Confirmar(p, TOKEN, s, 1) == nil, "confirmación")
	local nuevo = R.Consagrado(s, p.Elemento)
	exigir(nuevo.Elemento == "AIR" and nuevo.Generacion == 8, "estado nuevo")
	exigir(s.Elemento == "FIRE" and s.Generacion == 7, "mutó el estado anterior")
end)
