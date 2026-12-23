--!nocheck
-- ReglasVentanas (20/12): la parte pura del gestor universal de ventanas.
-- Cada prueba nombra el punto de §16 de la orden que cubre.

local R = cargar("ReplicatedStorage/Modules/ReglasVentanas")

local AREA = { W = 1280, H = 720 }
local LIM = { MinW = 300, MinH = 220 }

local function dentro(g, area)
	return g.X >= -1e-9 and g.Y >= -1e-9 and g.X + g.W <= area.W + 1e-9 and g.Y + g.H <= area.H + 1e-9
end

local function geo(x, y, w, h)
	return { X = x, Y = y, W = w, H = h }
end

local function cerca(a, b, msg)
	exigir(math.abs(a - b) < 1e-6, `{msg}: {a} ≠ {b}`)
end

prueba("ventanas 1: una ventana válida queda igual y dentro", function()
	local g = R.Ajustar(geo(100, 80, 600, 400), AREA, LIM)
	cerca(g.X, 100, "X")
	cerca(g.Y, 80, "Y")
	cerca(g.W, 600, "W")
	cerca(g.H, 400, "H")
	exigir(dentro(g, AREA), "afuera")
end)

prueba("ventanas 2-6: arrastrar hasta cada borde y cada esquina la deja pegada, nunca afuera", function()
	local g0 = geo(400, 200, 500, 300)
	local casos = {
		{ -5000, 0, 0, nil }, -- izquierda
		{ 5000, 0, AREA.W - 500, nil }, -- derecha
		{ 0, -5000, nil, 0 }, -- arriba
		{ 0, 5000, nil, AREA.H - 300 }, -- abajo
		{ -5000, -5000, 0, 0 },
		{ 5000, -5000, AREA.W - 500, 0 },
		{ -5000, 5000, 0, AREA.H - 300 },
		{ 5000, 5000, AREA.W - 500, AREA.H - 300 },
	}
	for i, c in casos do
		local g = R.Mover(g0, c[1], c[2], AREA, LIM)
		exigir(dentro(g, AREA), `caso {i} afuera`)
		cerca(g.W, 500, `caso {i} cambió el ancho`)
		if c[3] then
			cerca(g.X, c[3], `caso {i} X`)
		end
		if c[4] then
			cerca(g.Y, c[4], `caso {i} Y`)
		end
	end
end)

prueba("ventanas: el arrastre conserva el desplazamiento (sin salto al empezar)", function()
	local op =
		{ Ventana = "K", Tipo = "Mover", Puntero = "Mouse", InicioX = 700, InicioY = 30, Geo0 = geo(400, 10, 500, 300) }
	local g = R.Aplicar(op, 700, 30, 1, AREA, LIM)
	cerca(g.X, 400, "salto en X")
	cerca(g.Y, 10, "salto en Y")
	g = R.Aplicar(op, 760, 70, 1, AREA, LIM)
	cerca(g.X, 460, "X")
	cerca(g.Y, 50, "Y")
end)

prueba("ventanas 7-8: mínimo y máximo (declarados y del área)", function()
	local g = R.Ajustar(geo(0, 0, 10, 10), AREA, LIM)
	cerca(g.W, 300, "mínimo W")
	cerca(g.H, 220, "mínimo H")
	g = R.Ajustar(geo(0, 0, 99999, 99999), AREA, LIM)
	cerca(g.W, AREA.W, "máximo = área W")
	cerca(g.H, AREA.H, "máximo = área H")
	g = R.Ajustar(geo(0, 0, 99999, 99999), AREA, { MinW = 300, MinH = 220, MaxW = 800, MaxH = 500 })
	cerca(g.W, 800, "máximo declarado W")
	cerca(g.H, 500, "máximo declarado H")
end)

prueba("ventanas 9-12: los ocho bordes, ancho, alto y los dos a la vez, con el lado opuesto fijo", function()
	local g0 = geo(400, 200, 500, 300)
	local function r(borde, dx, dy)
		return R.Redimensionar(g0, borde, dx, dy, AREA, LIM)
	end
	-- derecha: crece el ancho, X fija
	local g = r("D", 100, 0)
	cerca(g.W, 600, "D ancho")
	cerca(g.X, 400, "D X fija")
	cerca(g.H, 300, "D no toca el alto")
	-- izquierda: el borde derecho queda fijo
	g = r("I", -100, 0)
	cerca(g.W, 600, "I ancho")
	cerca(g.X + g.W, 900, "I borde derecho fijo")
	-- abajo y arriba
	g = r("B", 0, 50)
	cerca(g.H, 350, "B alto")
	cerca(g.Y, 200, "B Y fija")
	g = r("A", 0, -50)
	cerca(g.H, 350, "A alto")
	cerca(g.Y + g.H, 500, "A borde de abajo fijo")
	-- esquinas: ancho y alto a la vez
	g = r("BD", 40, 30)
	cerca(g.W, 540, "BD W")
	cerca(g.H, 330, "BD H")
	cerca(g.X, 400, "BD X")
	cerca(g.Y, 200, "BD Y")
	g = r("AI", -40, -30)
	cerca(g.W, 540, "AI W")
	cerca(g.H, 330, "AI H")
	cerca(g.X + g.W, 900, "AI derecha fija")
	cerca(g.Y + g.H, 500, "AI abajo fija")
	g = r("AD", 40, -30)
	cerca(g.X, 400, "AD X fija")
	cerca(g.Y + g.H, 500, "AD abajo fija")
	g = r("BI", -40, 30)
	cerca(g.X + g.W, 900, "BI derecha fija")
	cerca(g.Y, 200, "BI Y fija")
end)

prueba("ventanas: achicar contra el mínimo no corre la ventana; agrandar contra el borde no la saca", function()
	local g0 = geo(400, 200, 500, 300)
	local g = R.Redimensionar(g0, "I", 5000, 0, AREA, LIM)
	cerca(g.W, 300, "mínimo")
	cerca(g.X + g.W, 900, "el borde derecho se movió")
	g = R.Redimensionar(g0, "I", -5000, 0, AREA, LIM)
	cerca(g.X, 0, "pasó el borde izquierdo")
	cerca(g.X + g.W, 900, "derecha fija")
	g = R.Redimensionar(g0, "BD", 5000, 5000, AREA, LIM)
	exigir(dentro(g, AREA), "afuera")
	cerca(g.X + g.W, AREA.W, "hasta el borde derecho")
	cerca(g.Y + g.H, AREA.H, "hasta el borde de abajo")
end)

prueba("ventanas 13-16: posiciones inválidas, tamaños negativos, NaN e infinito", function()
	local nan = 0 / 0
	for i, g0 in
		{
			geo(-9000, -9000, 500, 300),
			geo(9000, 9000, 500, 300),
			geo(100, 100, -50, -50),
			geo(nan, nan, nan, nan),
			geo(math.huge, -math.huge, math.huge, math.huge),
		}
	do
		local g = R.Ajustar(g0, AREA, LIM)
		exigir(dentro(g, AREA), `caso {i} afuera`)
		exigir(g.W >= 300 and g.H >= 220, `caso {i} más chica que el mínimo`)
		for _, n in { g.X, g.Y, g.W, g.H } do
			exigir(R.Finito(n), `caso {i}: número no finito`)
		end
	end
	local g = R.Mover(geo(100, 100, 400, 300), nan, math.huge, AREA, LIM)
	exigir(dentro(g, AREA) and R.Finito(g.X), "mover con NaN")
	g = R.Redimensionar(geo(100, 100, 400, 300), "BD", math.huge, nan, AREA, LIM)
	exigir(dentro(g, AREA) and R.Finito(g.W), "redimensionar con infinito")
end)

prueba("ventanas 17-18: cambio de resolución y de orientación (las resoluciones de la orden)", function()
	local guardada = R.Normalizar(geo(1500, 700, 380, 360), { W = 1920, H = 1080 })
	for _, a in
		{
			{ W = 1920, H = 1080 },
			{ W = 1600, H = 900 },
			{ W = 1366, H = 768 },
			{ W = 1280, H = 720 },
			{ W = 1024, H = 768 },
			{ W = 800, H = 600 },
			{ W = 390, H = 844 }, -- móvil vertical
			{ W = 844, H = 390 }, -- móvil apaisado
			{ W = 3440, H = 1440 }, -- ultrapanorámica
		}
	do
		local g = R.Desnormalizar(guardada, a, LIM)
		exigir(dentro(g, a), `{a.W}×{a.H}: afuera`)
		exigir(g.W >= math.min(300, a.W) - 1e-9, `{a.W}×{a.H}: más chica que el mínimo posible`)
	end
end)

prueba("ventanas: pantalla más chica que el mínimo = modo compacto (entra entera)", function()
	local chica = { W = 260, H = 180 }
	local g = R.Ajustar(geo(0, 0, 600, 400), chica, LIM)
	exigir(dentro(g, chica), "afuera")
	cerca(g.W, 260, "ancho = el área")
	cerca(g.H, 180, "alto = el área")
	local g2 = R.Redimensionar(g, "I", 100, 0, chica, LIM)
	exigir(dentro(g2, chica), "redimensionar en compacto la sacó")
end)

prueba("ventanas 19: cambio de escala (UIScale) en el arrastre", function()
	local op =
		{ Ventana = "K", Tipo = "Mover", Puntero = "Mouse", InicioX = 0, InicioY = 0, Geo0 = geo(100, 100, 400, 300) }
	-- Con UIScale 2 un movimiento de 100 px de pantalla son 50 unidades locales.
	local g = R.Aplicar(op, 100, 100, 2, AREA, LIM)
	cerca(g.X, 150, "X con escala 2")
	g = R.Aplicar(op, 100, 100, 0.5, AREA, LIM)
	cerca(g.X, 300, "X con escala 0,5")
	g = R.Aplicar(op, 100, 100, 0 / 0, AREA, LIM)
	exigir(R.Finito(g.X), "escala NaN")
end)

prueba("ventanas 20-21: persistencia (ida y vuelta) y restauración", function()
	local g = geo(222, 111, 640, 480)
	local n = R.Normalizar(g, AREA)
	exigir(R.ValidarGuardada(n) ~= nil, "lo normalizado no valida")
	local de = R.Desnormalizar(n, AREA, LIM)
	exigir(math.abs(de.X - 222) < 0.5 and math.abs(de.W - 640) < 0.5, "ida y vuelta")
	local m = R.Normalizar(g, AREA, true)
	exigir(m.Max == true and R.ValidarGuardada(m).Max == true, "maximizada")
	local maxi = R.Maximizada(AREA, LIM)
	exigir(dentro(maxi, AREA), "maximizada afuera")
	cerca(maxi.W, AREA.W - 2 * R.MargenMaximizada, "maximizada W")
end)

prueba("ventanas 22: perfil viejo o basura = sin preferencias (lugar de siempre)", function()
	for _, malo in
		{
			nil,
			"hola",
			42,
			{},
			{ X = 0.5, Y = 0.5, W = 0.5 },
			{ X = 0 / 0, Y = 0.5, W = 0.5, H = 0.5 },
			{ X = 2, Y = 0.5, W = 0.5, H = 0.5 },
			{ X = 0.5, Y = 0.5, W = 0, H = 0.5 },
			{ X = 0.5, Y = 0.5, W = 1.5, H = 0.5 },
			{ X = 0.5, Y = 0.5, W = 0.5, H = math.huge },
			{ X = 0.5, Y = 0.5, W = 0.5, H = 0.5, Max = "si" },
			{ X = 0.5, Y = 0.5, W = 0.5, H = 0.5, Basura = 1 },
		}
	do
		exigir(R.ValidarGuardada(malo) == nil, "aceptó " .. tostring(malo))
	end
	exigir(R.ValidarGuardada({ X = 0.5, Y = 0.5, W = 0.5, H = 0.5 }) ~= nil, "rechazó una buena")
end)

prueba("ventanas 23: perfiles por tipo de pantalla", function()
	exigir(R.PerfilPantalla(true) == "Movil", "móvil")
	exigir(R.PerfilPantalla(false) == "Escritorio", "escritorio")
	exigir(R.Perfiles.Movil and R.Perfiles.Escritorio and not R.Perfiles.Tablet, "perfiles válidos")
end)

prueba("ventanas: ids estables", function()
	exigir(R.IdValido("Habilidades") and R.IdValido("MapaMundo") and R.IdValido("Ventana_2"), "válidos")
	for _, malo in { "", string.rep("a", 33), "a/b", "con espacio", 7, nil } do
		exigir(not R.IdValido(malo), "aceptó " .. tostring(malo))
	end
	exigir(R.IdDeTitulo("🛡 Administración") == "Administracion", R.IdDeTitulo("🛡 Administración"))
	exigir(R.IdDeTitulo("Casa de Subastas") == "CasadeSubastas", R.IdDeTitulo("Casa de Subastas"))
	exigir(R.IdValido(R.IdDeTitulo("😀")), "id de un título sin letras")
end)

prueba("ventanas 24-25: varias abiertas, traer al frente, dentro de la banda", function()
	local p = R.NuevaPila(50, 89)
	R.Enfocar(p, "Mochila")
	R.Enfocar(p, "Habilidades")
	local o = R.Enfocar(p, "Mochila")
	exigir(o.Mochila > o.Habilidades, "la enfocada no quedó arriba")
	exigir(o.Habilidades >= 50 and o.Mochila <= 89, "fuera de la banda")
	-- Muchas: nunca pasan el tope.
	for i = 1, 100 do
		o = R.Enfocar(p, "V" .. i)
	end
	for g, n in o do
		exigir(n >= 50 and n <= 89, `{g}: {n} fuera de la banda`)
	end
	exigir(o.V100 == 89, "la última enfocada no está en el tope")
	R.Quitar(p, "V100")
	exigir(table.find(p.Orden, "V100") == nil, "no se quitó")
end)

prueba("ventanas 35: nunca se guarda por píxel (cientos de movimientos = un envío)", function()
	local g = R.NuevoGuardador(1.5)
	local op =
		{ Ventana = "K", Tipo = "Mover", Puntero = "Mouse", InicioX = 0, InicioY = 0, Geo0 = geo(100, 100, 400, 300) }
	local ultima
	for i = 1, 500 do
		ultima = R.Aplicar(op, i, i / 2, 1, AREA, LIM) -- el gestor NO marca acá
	end
	R.Marcar(g, "Escritorio/K", R.Normalizar(ultima, AREA), 10) -- al soltar
	local envios = R.ParaEnviar(g, 10)
	exigir(#envios == 1, `envíos: {#envios}`)
	exigir(#R.ParaEnviar(g, 10.1) == 0, "envió dos veces")
	-- Soltar otra vez enseguida: espera al intervalo y manda lo último.
	R.Marcar(g, "Escritorio/K", { X = 0.1, Y = 0.1, W = 0.3, H = 0.3 }, 10.5)
	R.Marcar(g, "Escritorio/K", { X = 0.2, Y = 0.2, W = 0.3, H = 0.3 }, 10.6)
	exigir(#R.ParaEnviar(g, 11) == 0, "no respetó el intervalo")
	envios = R.ParaEnviar(g, 11.6)
	exigir(#envios == 1 and envios[1].Valor.X == 0.2, "no mandó lo último")
	-- Otra ventana no espera a la primera.
	R.Marcar(g, "Escritorio/I", nil, 11.7)
	envios = R.ParaEnviar(g, 11.7)
	exigir(#envios == 1 and envios[1].Clave == "Escritorio/I" and envios[1].Valor == nil, "restaurar = borrar")
end)

prueba("ventanas: proporción fija solo si se declara", function()
	local lim = { MinW = 200, MinH = 200, Proporcion = 1 }
	local g = R.Redimensionar(geo(100, 100, 400, 400), "D", 100, 0, AREA, lim)
	cerca(g.W / g.H, 1, "proporción")
	g = R.Redimensionar(geo(100, 100, 400, 400), "BD", 100, 300, AREA, lim)
	cerca(g.W / g.H, 1, "proporción en esquina")
	exigir(dentro(g, AREA), "afuera")
	g = R.Redimensionar(geo(100, 100, 400, 300), "D", 100, 0, AREA, LIM)
	exigir(math.abs(g.W / g.H - 400 / 300) > 0.01, "impuso proporción sin declararla")
end)

prueba("ventanas: grosor de bordes táctil más grande", function()
	exigir(R.GrosorBorde(true) > R.GrosorBorde(false), "táctil")
	exigir(R.GrosorBorde(true) >= 20, "zona táctil chica")
end)

prueba("ventanas: escribir en el perfil valida, respeta el tope y no toca lo demás", function()
	local buena = { X = 0.5, Y = 0.5, W = 0.4, H = 0.4 }
	local ok, t = R.Escribir(nil, "Escritorio", "Habilidades", buena)
	exigir(ok and t.Escritorio.Habilidades.W == 0.4, "primera")
	ok, t = R.Escribir(t, "Movil", "Habilidades", { X = 0.5, Y = 0.5, W = 1, H = 1 })
	exigir(ok and t.Escritorio.Habilidades.W == 0.4 and t.Movil.Habilidades.W == 1, "el móvil pisó al escritorio")
	-- Inválidos: no cambian nada.
	for _, caso in
		{
			{ "Tablet", "Habilidades", buena },
			{ "Escritorio", "con espacio", buena },
			{ "Escritorio", "Habilidades", { X = 0 / 0, Y = 0.5, W = 0.4, H = 0.4 } },
			{ "Escritorio", "Habilidades", "texto" },
		}
	do
		local ok2, t2 = R.Escribir(t, caso[1], caso[2], caso[3])
		exigir(not ok2 and t2 == t, "aceptó un caso inválido")
	end
	-- Borrar (restaurar una).
	ok, t = R.Escribir(t, "Escritorio", "Habilidades", nil)
	exigir(ok and t.Escritorio == nil and t.Movil.Habilidades ~= nil, "borrar")
	-- Tope.
	local lleno = nil
	for i = 1, R.MaxGuardadas do
		ok, lleno = R.Escribir(lleno, "Escritorio", "V" .. i, buena)
		exigir(ok, "llenando " .. i)
	end
	ok = R.Escribir(lleno, "Escritorio", "Otra", buena)
	exigir(not ok, "pasó el tope")
	ok = R.Escribir(lleno, "Escritorio", "V1", { X = 0.1, Y = 0.1, W = 0.4, H = 0.4 })
	exigir(ok, "con el tope lleno no se puede actualizar una existente")
	-- Basura vieja en el perfil se descarta al escribir.
	ok, t = R.Escribir({ Escritorio = { Mala = { X = 9 }, Buena = buena }, Raro = {} }, "Escritorio", "K", buena)
	exigir(ok and t.Escritorio.Mala == nil and t.Escritorio.Buena and t.Raro == nil, "no limpió la basura")
end)

------------------------------------------------------------------------
-- Organización rápida (orden del 21/12)
------------------------------------------------------------------------

local PANTALLAS = {
	{ "monitor 1920×1080", { W = 1920, H = 1044 }, false },
	{ "monitor 1280×720", { W = 1280, H = 684 }, false },
	{ "tablet horizontal", { W = 1024, H = 732 }, true },
	{ "tablet vertical", { W = 768, H = 988 }, true },
	{ "teléfono horizontal", { W = 844, H = 354 }, true },
	{ "teléfono vertical", { W = 390, H = 808 }, true },
}
local TODOS = { "Izquierda", "Centro", "Derecha", "Original", "Compacto", "Mediano", "Completa" }

prueba("presets 3-4, 12: cada preset en cada pantalla queda entero dentro y sobre el mínimo", function()
	for _, p in PANTALLAS do
		local area = p[2]
		local actual = R.Ajustar(geo(50, 40, 700, 500), area, LIM)
		local inicial = R.Ajustar(R.Centrada(640, 480, area), area, LIM)
		for _, n in TODOS do
			local g, max = R.Preset(n, actual, inicial, area, LIM)
			exigir(dentro(g, area), `{n} en {p[1]} afuera`)
			local minW, minH = R.Tamanos(LIM, area)
			exigir(g.W >= minW - 1e-9 and g.H >= minH - 1e-9, `{n} en {p[1]} bajo el mínimo`)
			exigir(max == (n == "Completa"), `{n}: maximizada {tostring(max)}`)
		end
	end
end)

prueba("presets 10: un preset se guarda y se recupera como un arrastre (misma geometría)", function()
	local area = AREA
	local g = R.Preset("Mediano", geo(100, 100, 400, 300), geo(0, 0, 640, 480), area, LIM)
	local vuelta = R.Desnormalizar(R.Normalizar(g, area), area, LIM)
	exigir(
		math.abs(vuelta.X - g.X) < 1 and math.abs(vuelta.W - g.W) < 1 and math.abs(vuelta.H - g.H) < 1,
		"no vuelve igual"
	)
	exigir(R.ValidarGuardada(R.Normalizar(g, area)) ~= nil, "no pasa la validación del servidor")
end)

prueba("presets 5: en la tablet, Izquierda y Derecha dejan dos ventanas lado a lado sin pisarse", function()
	local area = { W = 1024, H = 732 }
	exigir(R.PuedeDividir(area, LIM), "una tablet horizontal debería dividir")
	local a = R.Preset("Izquierda", geo(300, 200, 500, 400), geo(0, 0, 640, 480), area, LIM)
	local b = R.Preset("Derecha", geo(300, 200, 500, 400), geo(0, 0, 640, 480), area, LIM)
	exigir(a.X + a.W <= b.X, `se pisan: {a.X + a.W} > {b.X}`)
	exigir(a.W >= R.AnchoLegible and b.W >= R.AnchoLegible, "una mitad ilegible")
	cerca(a.Y, b.Y, "a distinta altura")
end)

prueba("presets 6: en el teléfono no se ofrecen mitades ni ventanas chicas", function()
	for _, p in PANTALLAS do
		local area, tactil = p[2], p[3]
		local clase = R.ClasePantalla(area, tactil)
		local pos, tam = R.PresetsDisponibles(clase, area, LIM)
		if clase == "Telefono" then
			exigir(not table.find(pos, "Izquierda") and not table.find(pos, "Derecha"), `{p[1]}: ofrece mitades`)
			exigir(not table.find(tam, "Compacto"), `{p[1]}: ofrece compacto`)
			exigir(table.find(tam, "Completa") ~= nil, `{p[1]}: sin pantalla completa`)
		end
		exigir(
			table.find(pos, "Centro") and table.find(pos, "Original") and table.find(tam, "Mediano"),
			`{p[1]}: falta lo básico`
		)
	end
	exigir(R.ClasePantalla({ W = 844, H = 354 }, true) == "Telefono", "teléfono horizontal")
	exigir(R.ClasePantalla({ W = 1024, H = 732 }, true) == "Tablet", "tablet")
	exigir(R.ClasePantalla({ W = 844, H = 354 }, false) == "Escritorio", "sin táctil es escritorio (también consola)")
end)

prueba("presets 5: una ventana con mínimo ancho no se divide aunque la pantalla sea grande", function()
	local ancha = { MinW = 700, MinH = 300 }
	exigir(not R.PuedeDividir({ W = 1280, H = 720 }, ancha), "700 no entra dos veces en 1280")
	local _, tam = R.PresetsDisponibles("Escritorio", { W = 1280, H = 720 }, ancha)
	local pos = R.PresetsDisponibles("Escritorio", { W = 1280, H = 720 }, ancha)
	exigir(not table.find(pos, "Izquierda"), "ofrece mitades imposibles")
	exigir(#tam == 3, "tamaños")
	-- Llamado igual (un cliente viejo): va al costado con su tamaño, entera.
	local g = R.Preset("Derecha", geo(100, 100, 800, 400), geo(0, 0, 800, 400), { W = 1280, H = 720 }, ancha)
	exigir(dentro(g, { W = 1280, H = 720 }) and g.W >= 700, "fuera o bajo el mínimo")
end)

prueba("presets: entradas hostiles no sacan la ventana del área", function()
	local area = AREA
	for _, actual in { geo(0 / 0, 0 / 0, 0 / 0, 0 / 0), geo(math.huge, -math.huge, 1e9, -5), geo(-9000, 9000, 1, 1) } do
		for _, n in TODOS do
			local g = R.Preset(n, actual, actual, area, LIM)
			exigir(dentro(g, area) and R.Finito(g.X) and R.Finito(g.W), `{n} con basura afuera`)
		end
	end
	local g = R.Preset("Inexistente", geo(10, 10, 400, 300), geo(0, 0, 1, 1), area, LIM)
	exigir(dentro(g, area), "preset desconocido")
end)

prueba("presets 9: la ayuda muestra solo los controles del dispositivo en uso", function()
	for _, modo in { "Mover", "Tamano" } do
		local mando = R.TextoAjuste(modo, "Mando")
		local teclado = R.TextoAjuste(modo, "Teclado")
		local tactil = R.TextoAjuste(modo, "Tactil")
		for _, palabra in { "Enter", "Esc", "Tab", "WASD", "flechas" } do
			exigir(not string.find(mando, palabra, 1, true), `el mando dice {palabra}`)
			exigir(not string.find(tactil, palabra, 1, true), `el táctil dice {palabra}`)
		end
		for _, palabra in { "LB", "RT", " A:", " B:" } do
			exigir(not string.find(teclado, palabra, 1, true), `el teclado dice {palabra}`)
		end
		exigir(string.find(mando, "LB/RB", 1, true) and string.find(teclado, "Esc", 1, true), "faltan controles")
	end
	exigir(R.Dispositivo("Gamepad1") == "Mando" and R.Dispositivo("Gamepad4") == "Mando", "mando")
	exigir(R.Dispositivo("Touch") == "Tactil" and R.Dispositivo("MouseButton1") == "Teclado", "otros")
	exigir(R.EtiquetaAjuste("Tactil") == nil, "en táctil no se ofrece el ajuste por teclas")
	exigir(string.find(R.EtiquetaAjuste("Mando") :: string, "mando", 1, true) ~= nil, "etiqueta del mando")
end)

prueba("presets 8: recorrer las ventanas abiertas da la vuelta en los dos sentidos", function()
	local l = { "Habilidades", "Inventario", "Talentos" }
	exigir(R.Siguiente(l, "Talentos", 1) == "Habilidades", "siguiente da la vuelta")
	exigir(R.Siguiente(l, "Habilidades", -1) == "Talentos", "anterior da la vuelta")
	exigir(R.Siguiente(l, "Otra", 1) == "Habilidades", "sin la actual: la primera")
	exigir(R.Siguiente({}, "x", 1) == nil, "vacía")
end)

prueba("ventanas 1: doble clic en el título (tiempo y distancia)", function()
	exigir(R.EsDobleClic(1, 100, 100, 1.2, 103, 98), "doble clic")
	exigir(not R.EsDobleClic(1, 100, 100, 1.5, 100, 100), "demasiado lento")
	exigir(not R.EsDobleClic(1, 100, 100, 1.1, 140, 100), "arrastre, no doble clic")
	exigir(not R.EsDobleClic(nil, nil, nil, 1, 0, 0), "primer clic")
	-- Un mismo clic que llega dos veces en el mismo cuadro (la franja de
	-- agarre y el texto del título) no es doble clic: maximizaba la ventana
	-- al empezar a arrastrarla y cortaba el arrastre (reporte del 21/12).
	exigir(not R.EsDobleClic(1, 100, 100, 1, 100, 100), "mismo aviso dos veces")
	exigir(not R.EsDobleClic(1, 100, 100, 1.016, 100, 100), "dos avisos en el mismo cuadro")
	-- Los rótulos del menú no usan símbolos que la fuente no tiene.
	for _, texto in R.NombrePreset do
		exigir(not string.find(texto, "[\128-\255]"), `rótulo sin símbolos: {texto}`)
	end
end)
