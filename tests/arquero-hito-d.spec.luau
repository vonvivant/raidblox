--!nocheck
-- Arquero, hito D: las ocho de Categoría II.
--
-- Puras: elementos y resistencias, munición de la ráfaga cortada en cada
-- flecha, trampas (instancia, alcance, desarme), gancho y la configuración
-- de cada habilidad contra el documento. Lo que depende de Roblox (el vuelo
-- real, la explosión en el mundo, el registro de trampas, el movimiento)
-- está fijado por contratos estáticos y queda para Studio.

local A = cargar("ReplicatedStorage/Configs/ArqueroConfig")
local AsesinoConfig = cargar("ReplicatedStorage/Configs/AsesinoConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local E = cargar("ReplicatedStorage/Modules/EfectosCombate")
local M = cargar("ReplicatedStorage/Modules/Municion")
local Mec = cargar("ReplicatedStorage/Modules/Mecanismos")
local G = cargar("ReplicatedStorage/Modules/Geometria")

local function hab(id)
	for _, h in A.Habilidades do
		if h.Id == id then
			return h
		end
	end
	return nil
end

local function efecto(h, tipo)
	for _, e in h.Efectos do
		if e.Tipo == tipo then
			return e
		end
	end
	return nil
end

local function cerca(a, b)
	return math.abs(a - b) < 1e-9
end

------------------------------------------------------------------ elementos

prueba("elementos: la resistencia (ResistenciaFuego, ResistenciaHielo, ResistenciaVeneno) reduce el daño", function()
	exigir(E.FactorElemental(nil) == 1, "sin resistencia, daño completo")
	exigir(cerca(E.FactorElemental(0.3), 0.7), "30 % de resistencia")
	exigir(E.FactorElemental(1) == 0, "resistencia total: inmune")
	exigir(E.FactorElemental(5) == 0, "de más se acota a inmune")
	exigir(E.FactorElemental(-2) == 1, "negativa no multiplica")
	exigir(E.FactorElemental(0 / 0) == 1, "NaN no rompe")
	exigir(E.FactorElemental("mucha") == 1, "un atributo de otro tipo se ignora")
end)

prueba("009 fuego: explota en 6 studs con daño de fuego y quemadura; la flecha sola no daña", function()
	local h = hab("FlechaFuegoExplosiva")
	exigir(h.Balistica.Explosion and h.Balistica.Explosion.Radio == 6, "explosión de 6 studs")
	exigir(h.Radio == 6, "Radio documentado 6")
	local d, q = efecto(h, "Danio"), efecto(h, "DanioTiempo")
	exigir(d and d.Elemento == "Fuego", "daño de fuego")
	exigir(q and q.Elemento == "Fuego" and q.Duracion > 0, "quemadura de fuego")
	exigir(q.Veneno == nil, "la quemadura no es un veneno (el Festín no la detona)")
end)

prueba("011 hielo: inmoviliza 3 s, no aturde", function()
	local h = hab("FlechaHieloCongelante")
	local i = efecto(h, "Inmovilizar")
	exigir(i and i.Duracion == 3, "Inmovilizar 3 s")
	exigir(efecto(h, "Aturdir") == nil, "congelar no es aturdir")
	exigir(efecto(h, "Danio").Elemento == "Hielo", "daño de hielo")
end)

prueba("013 veneno: 8 s, con nombre propio y tope de dosis, distinto de los del Asesino", function()
	local v = efecto(hab("FlechaVenenoPersistente"), "DanioTiempo")
	exigir(v.Duracion == 8, "8 s")
	exigir(v.Veneno == "ToxinaArquero" and v.MaxStacks == 2, "veneno tipado con 2 dosis")
	exigir(v.Elemento == "Veneno", "elemento veneno")
	for _, h in AsesinoConfig.Habilidades do
		for _, e in h.Efectos do
			if e.Veneno then
				exigir(e.Veneno ~= v.Veneno, `{h.Id} usa el mismo nombre de veneno`)
			end
		end
	end
end)

prueba("015 Ojo de Halcón: +35 pp de crítico 10 s, por bono (no toca stats base)", function()
	local b = efecto(hab("OjoHalcon"), "Bono")
	exigir(b.Stat == "Critico" and b.Puntos == 35 and b.Duracion == 10, "+35 pp 10 s")
	exigir(ClassConfig.CriticoMaximo ~= nil, "el motor tiene tope de crítico")
	-- El tope se respeta: la probabilidad con el bono nunca pasa del máximo.
	local p = E.Probabilidad(
		0.5,
		{ { Fuente = "OjoHalcon", Stat = "Critico", Puntos = 35, Hasta = 100 } },
		"Critico",
		50,
		ClassConfig.CriticoMaximo
	)
	exigir(p <= ClassConfig.CriticoMaximo + 1e-9, `probabilidad {p} pasa el tope`)
	local vencido =
		E.Probabilidad(0.1, { { Fuente = "OjoHalcon", Stat = "Critico", Puntos = 35, Hasta = 100 } }, "Critico", 100, 1)
	exigir(cerca(vencido, 0.1), "vencido no suma")
end)

prueba("016 silenciadora: interrumpe y silencia 3 s solo al impactar", function()
	local h = hab("FlechaSilenciadora")
	exigir(efecto(h, "Interrumpir") ~= nil and efecto(h, "Silenciar").Duracion == 3, "interrumpe y silencia 3 s")
	exigir(h.Balistica ~= nil and h.EfectosPropios == nil, "nada al lanzar: todo al impactar")
end)

prueba("Cat II: 120 s exactos, persistidos (pasan de la recarga larga) y sin talentos de recarga", function()
	for _, h in A.Habilidades do
		if h.Categoria == 2 then
			exigir(h.Cooldown == 120 and h.RecargaExacta, `{h.Id}: 120 exactos`)
			exigir(h.Cooldown >= ClassConfig.CooldownLargo, `{h.Id}: se guarda en el perfil (sobrevive a reconectar)`)
			exigir(E.Recarga(h.Cooldown, 0.5, 0.5, h.RecargaExacta) == 120, `{h.Id}: ni talentos ni prisa`)
		end
	end
end)

------------------------------------------------------------------ ráfaga

prueba("012 ráfaga: cinco flechas, cobra cinco, al objetivo elegido", function()
	local h = hab("DisparoMultitudinario")
	exigir(h.Balistica.Rafaga.Cantidad == 5 and h.Balistica.Municion == 5, "5 y 5")
	exigir(h.Balistica.Rafaga.Intervalo > 0, "intervalo configurable")
	exigir(not h.ObjetivoOpcional and h.Objetivo == "Enemigo", "necesita un objetivo")
end)

prueba("012 ráfaga: cortada tras 0, 1, 2, 3 o 4 flechas devuelve exactamente las no disparadas", function()
	for disparadas = 0, 4 do
		local libro = M.Libro()
		M.Anotar(libro, "r", "Flecha", 5, 0)
		for _ = 1, disparadas do
			exigir(M.Usar(libro, "r", 1), "marca la flecha")
		end
		local item, sobran = M.Cerrar(libro, "r")
		exigir(item == "Flecha" and sobran == 5 - disparadas, `tras {disparadas}: devuelve {sobran}`)
		local item2, sobran2 = M.Cerrar(libro, "r")
		exigir(item2 == nil and sobran2 == 0, "una sola vez")
	end
end)

prueba("012 ráfaga: completa no devuelve nada; no se marcan más flechas de las cobradas", function()
	local libro = M.Libro()
	M.Anotar(libro, "r", "Flecha", 5, 0)
	for _ = 1, 5 do
		M.Usar(libro, "r", 1)
	end
	exigir(not M.Usar(libro, "r", 1), "la sexta no existe")
	exigir(M.Cerrar(libro, "r") == nil, "completa: nada que devolver")
	exigir(not M.Usar(libro, "r", 1), "después de cerrar no se marca")
	local l2 = M.Libro()
	exigir(not M.Usar(l2, "nada", 1), "sin cobro no se marca")
	M.Anotar(l2, "x", "Flecha", 5, 0)
	exigir(not M.Usar(l2, "x", 0 / 0) and not M.Usar(l2, "x", 0), "cantidades inválidas")
end)

prueba("012 ráfaga: si no sale ni la primera, se devuelve todo (y maná y recarga)", function()
	local libro = M.Libro()
	M.Anotar(libro, "r", "Flecha", 5, 0)
	local item, n = M.Reembolsar(libro, "r")
	exigir(item == "Flecha" and n == 5, "las cinco")
	exigir(M.Cerrar(libro, "r") == nil, "y no se devuelve otra vez al cerrar")
end)

------------------------------------------------------------------ trampas

prueba("010 trampa: puesta en una mazmorra es de esa instancia, nunca «mundo»", function()
	exigir(Mec.InstanciaDeTrampa("mazmorra:7") == "mazmorra:7", "en la mazmorra")
	exigir(Mec.InstanciaDeTrampa(nil) == "mundo", "afuera")
	exigir(Mec.InstanciaDeTrampa("") == "mundo" and Mec.InstanciaDeTrampa("mundo") == "mundo", "vacías")
end)

prueba("010 trampa: en otra instancia no se ve ni se toca", function()
	exigir(Mec.TrampaAlAlcance("mundo", false), "en el mundo, todos")
	exigir(Mec.TrampaAlAlcance("mazmorra:7", true), "en la mazmorra, los autorizados")
	exigir(not Mec.TrampaAlAlcance("mazmorra:7", false), "otra instancia: no")
end)

prueba("010 trampa: la desarma un Asesino enemigo; ni su dueño ni un aliado", function()
	local DUENIO, ENEMIGO, ALIADO = 1, 2, 3
	local t = Mec.NuevaTrampa({
		Id = "oculta:1:1",
		Instancia = "mazmorra:7",
		Dificultad = "Comun",
		Origen = "Jugador",
		Duenio = DUENIO,
		AlFallar = "Armada",
	})
	exigir(t ~= nil, "se crea")
	Mec.MarcarDetectada(t, DUENIO, 100)
	exigir(Mec.LaVe(t, DUENIO, 10), "el dueño la ve")
	exigir(not Mec.LaVe(t, ENEMIGO, 10), "el enemigo no, hasta detectarla")
	Mec.MarcarDetectada(t, ENEMIGO, 40)
	Mec.MarcarDetectada(t, ALIADO, 40)
	exigir(Mec.PuedeDesarmar(t, ENEMIGO, 10, true, {}) == nil, "el enemigo puede")
	exigir(Mec.PuedeDesarmar(t, DUENIO, 10, false, {}) ~= nil, "el dueño no")
	exigir(Mec.PuedeDesarmar(t, ALIADO, 10, false, {}) ~= nil, "un aliado no")
end)

prueba("010 trampa: salta una sola vez; dos jugadores tienen trampas independientes", function()
	local function nueva(id, duenio)
		return Mec.NuevaTrampa({
			Id = id,
			Instancia = "mundo",
			Dificultad = "Comun",
			Origen = "Jugador",
			Duenio = duenio,
			AlFallar = "Armada",
		})
	end
	local a, b = nueva("oculta:1:1", 1), nueva("oculta:2:1", 2)
	exigir(Mec.Disparar(a), "la de 1 salta")
	exigir(not Mec.Disparar(a), "no salta dos veces")
	exigir(Mec.Disparar(b), "la de 2 sigue armada")
	exigir(
		Mec.NuevaTrampa({ Id = "x", Instancia = "mundo", Dificultad = "Comun", Origen = "Jugador", AlFallar = "Armada" })
			== nil,
		"sin dueño no hay trampa de jugador"
	)
end)

prueba("010 trampa: valores del documento", function()
	local T = A.Balance.Trampa
	exigir(T.Inmovilizar == 4, "inmoviliza 4 s")
	exigir(T.Max >= 1 and T.Duracion > 0 and T.Duracion < 120, "límite y vencimiento (antes de la próxima recarga)")
end)

------------------------------------------------------------------ gancho

prueba("014 gancho: pared, suelo y techo", function()
	local p = G.DestinoGancho(Vector3.new(10, 8, 0), Vector3.new(-1, 0, 0), 1.5)
	exigir(p and cerca(p.X, 8.5) and cerca(p.Y, 8), "pared: un poco afuera de ella")
	local s = G.DestinoGancho(Vector3.new(3, 0, 3), Vector3.new(0, 1, 0), 1.5)
	exigir(s and cerca(s.X, 3) and cerca(s.Z, 3), "suelo: ahí mismo")
	local t, motivo = G.DestinoGancho(Vector3.new(0, 20, 0), Vector3.new(0, -1, 0), 1.5)
	exigir(t == nil and motivo ~= nil, "techo: no")
	local inclinado = G.DestinoGancho(Vector3.new(0, 20, 0), Vector3.new(0.6, -0.8, 0), 1.5)
	exigir(inclinado == nil, "techo inclinado: tampoco")
	exigir(G.DestinoGancho(Vector3.new(0, 0, 0), Vector3.new(0, 0, 0), 1.5) == nil, "normal nula")
	exigir(G.DestinoGancho(Vector3.new(0, 0, 0), Vector3.new(0 / 0, 0, 0), 1.5) == nil, "normal NaN")
end)

prueba("014 gancho: alcance y subida configurados; necesita la mira", function()
	local h = hab("SaltoPendulo")
	exigir(h.Rango > 0 and h.UsaApunte, "alcance y mira")
	exigir(A.Balance.Gancho.Subida > 3, "sube más que una voltereta")
end)
