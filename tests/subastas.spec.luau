--!strict
-- Reglas puras de la Casa de Subastas, sobre todo las pujas (SubastaConfig).
-- Las operaciones contra el DataStore (publicar, pujar, cerrar, reembolsos) hay
-- que probarlas en Studio: acá se cubre lo que decide los montos y los permisos.

local Subasta = cargar("ReplicatedStorage/Configs/SubastaConfig")
local GameConfig = cargar("ReplicatedStorage/Configs/GameConfig")

local CFG = GameConfig.Subastas
local PUJA = CFG.Puja

-- Una publicación mínima, como la ve la ventana.
local function puesta(campos: { [string]: any }?): any
	local p: { [string]: any } = {
		Tipo = "Puja",
		Precio = 100,
		Expira = os.time() + 7200,
		Estado = "Activa",
		VendedorId = 1,
	}
	for clave, valor in campos or {} do
		p[clave] = valor
	end
	return p
end

prueba("subastas: la casa es una sola para todos los bandos", function()
	-- Separarlas por bando dejaría a los Neutrales, que son pocos, sin mercado.
	exigir(CFG.PorBando == false, "las subastas no se separan por bando")
end)

prueba("subastas: tipos de publicación y compatibilidad con las viejas", function()
	exigir(Subasta.Tipos.Precio and Subasta.Tipos.Puja, "los dos tipos tienen que existir")
	-- Ojo: no alcanza con pasar Tipo = nil (una clave con nil no existe), así
	-- que la vieja se arma a mano, como la leería el DataStore.
	local vieja: any = { Precio = 100, Expira = os.time() + 7200, Estado = "Activa", VendedorId = 1 }
	exigir(not Subasta.EsPuja(vieja), "una publicación sin tipo es de precio fijo")
	exigir(Subasta.PrecioFinal(vieja) == 100, "la de precio fijo cobra su precio")
	exigir(Subasta.PuedeCancelar(vieja), "la de precio fijo siempre se puede retirar")
	exigir(Subasta.EsPuja(puesta()), "con Tipo Puja sí es puja")
end)

prueba("subastas: la primera puja paga el precio inicial", function()
	local p = puesta({ Precio = 250 })
	exigir(Subasta.PujaActual(p) == 0, "todavía nadie pujó")
	exigir(Subasta.MinimaPuja(p) == 250, "la primera puja es el precio inicial")
	exigir(Subasta.MontoValido(p, 250), "ofrecer el inicial alcanza")
	exigir(not Subasta.MontoValido(p, 249), "ofrecer menos no")
	exigir(Subasta.PrecioFinal(p) == 0, "sin pujas no hay precio final")
end)

prueba("subastas: cada puja tiene que superar a la anterior por el paso", function()
	-- Con el 5%: 1.000 -> hay que ofrecer 1.050. Si el 5% fuera menos que el
	-- piso, manda el piso (si no, una subasta de un millón se ganaría por una
	-- moneda de diferencia).
	local mil = puesta({ Puja = 1000 })
	exigir(Subasta.MinimaPuja(mil) == 1050, "paso del 5%: " .. Subasta.MinimaPuja(mil))
	exigir(not Subasta.MontoValido(mil, 1001), "un peso más no alcanza")
	exigir(Subasta.MontoValido(mil, 1050), "el 5% sí")

	local chica = puesta({ Puja = 10 })
	exigir(Subasta.MinimaPuja(chica) == 10 + PUJA.IncrementoPiso, "en montos chicos manda el piso")
	exigir(PUJA.IncrementoPiso >= 1 and PUJA.IncrementoMinimo > 0, "el paso no puede ser cero")

	-- Montos imposibles: el servidor los rechaza antes de tocar el perfil.
	exigir(not Subasta.MontoValido(mil, 1050.5), "no se puja con decimales")
	exigir(not Subasta.MontoValido(mil, CFG.PrecioMaximo + 1), "no se pasa del tope")
	exigir(not Subasta.MontoValido(mil, 0 / 0), "NaN no es un monto")
	exigir(not Subasta.MontoValido(mil, math.huge), "infinito tampoco")
	exigir(not Subasta.MontoValido(mil, "1050" :: any), "ni un texto")
end)

prueba("subastas: pujar al final corre el cierre, pero no para siempre", function()
	local ahora = os.time()
	-- Lejos del cierre no se mueve nada.
	local tranquila = puesta({ Expira = ahora + 3600 })
	exigir(Subasta.NuevoCierre(tranquila, ahora) == tranquila.Expira, "lejos del final no se extiende")
	exigir(not Subasta.SeExtiende(tranquila, ahora), "y SeExtiende dice lo mismo")

	-- En los últimos minutos, el cierre se corre: así no se gana apareciendo un
	-- segundo antes del final.
	local ajustada = puesta({ Expira = ahora + 30 })
	exigir(Subasta.SeExtiende(ajustada, ahora), "una puja al final extiende")
	exigir(Subasta.NuevoCierre(ajustada, ahora) == ahora + PUJA.ExtensionSegundos, "corre la extensión completa")

	-- Pero hay tope: si no, dos jugadores podrían estirarla indefinidamente.
	local estirada = puesta({ Expira = ahora + 30, Extensiones = PUJA.MaxExtensiones })
	exigir(not Subasta.SeExtiende(estirada, ahora), "con el tope alcanzado ya no se extiende")
	exigir(PUJA.MaxExtensiones >= 1 and PUJA.ExtensionSegundos > 0, "la extensión tiene que existir")
end)

prueba("subastas: una subasta con pujas no se puede retirar", function()
	-- Si se pudiera, el vendedor miraría la oferta y la retiraría si no le gusta.
	exigir(Subasta.PuedeCancelar(puesta()), "sin pujas todavía se puede cancelar")
	exigir(not Subasta.PuedeCancelar(puesta({ Puja = 300, PujadorId = 2 })), "con una puja ya no")
end)

prueba("subastas: el impuesto y el depósito salen de los montos correctos", function()
	-- El que gana paga su puja; al vendedor le queda eso menos el impuesto.
	local p = puesta({ Precio = 100, Puja = 500, PujadorId = 2 })
	exigir(Subasta.PrecioFinal(p) == 500, "gana la puja, no el precio inicial")
	exigir(Subasta.Neto(500) == 500 - math.floor(500 * CFG.Impuesto), "neto del vendedor")
	exigir(Subasta.Neto(500) < 500, "el impuesto siempre descuenta algo")
	-- El depósito se cobra al publicar, cuando lo único que se sabe es el inicial.
	exigir(Subasta.Deposito(100) == math.floor(100 * CFG.Deposito), "depósito sobre el precio inicial")
	exigir(Subasta.Deposito(1) >= 1, "el depósito nunca es cero")
end)

prueba("subastas: el texto de la ventana dice de qué se trata", function()
	local vieja: any = { Precio = 100, Expira = os.time() + 7200 }
	exigir(string.find(Subasta.Texto(vieja), "100") ~= nil, "precio fijo muestra el precio")
	exigir(string.find(Subasta.Texto(puesta()), "desde") ~= nil, "sin pujas invita desde el inicial")
	exigir(string.find(Subasta.Texto(puesta({ Puja = 700 })), "700") ~= nil, "con pujas muestra la más alta")
end)
