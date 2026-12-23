--!nocheck
local R = cargar("ReplicatedStorage/Modules/ReglasChaman")

local function totems(...)
	local l = {}
	for i, creado in { ... } do
		table.insert(l, { Id = i, Creado = creado })
	end
	return l
end

prueba("chaman: cupo de tótems 2/4, reemplazo del más viejo y gemelos de dos plazas", function()
	local salen = R.Reemplazos(totems(), 2, 1)
	exigir(salen and #salen == 0, "vacío: entra sin sacar")
	salen = R.Reemplazos(totems(10, 20), 2, 1)
	exigir(salen and #salen == 1 and salen[1] == 1, "lleno: sale el más viejo")
	salen = R.Reemplazos(totems(20, 10), 2, 1)
	exigir(salen and salen[1] == 2, "el más viejo por hora, no por posición")
	salen = R.Reemplazos(totems(10, 20), 2, 2)
	exigir(salen and #salen == 2, "gemelos con cupo lleno: salen los dos")
	salen = R.Reemplazos(totems(10), 2, 2)
	exigir(salen and #salen == 1 and salen[1] == 1, "gemelos con uno puesto: sale ese")
	exigir(R.Reemplazos(totems(), 2, 3) == nil, "tres de una vez no entran en 2")
	salen = R.Reemplazos(totems(1, 2, 3, 4), 4, 2)
	exigir(salen and #salen == 2 and salen[1] == 1 and salen[2] == 2, "Avatar: cupo 4")
	salen = R.Reemplazos(totems(5, 5), 2, 1)
	exigir(salen and salen[1] == 1, "misma hora: desempate por Id")
	local fin = R.Recortar(totems(1, 2, 3, 4), 2)
	exigir(#fin == 2 and fin[1] == 1 and fin[2] == 2, "fin del Avatar: quedan los dos más nuevos")
	exigir(#R.Recortar(totems(1, 2), 2) == 0, "con dos, nada que recortar")
	-- Nunca se pasa del cupo, con cualquier combinación.
	for n = 0, 6 do
		for nuevos = 1, 2 do
			local l = {}
			for i = 1, n do
				table.insert(l, { Id = i, Creado = i })
			end
			local s = R.Reemplazos(l, 4, nuevos)
			exigir(s ~= nil and n - #s + nuevos <= 4, `n={n} nuevos={nuevos}`)
		end
	end
end)

prueba("chaman: maldiciones renuevan sin acumular y vale la más fuerte", function()
	local l = {}
	R.Poner(l, "A", 0.8, 10, 0, 1)
	R.Poner(l, "A", 0.8, 12, 1, 2)
	exigir(#l == 1 and l[1].Hasta == 12 and l[1].Factor == 0.8, "misma fuente renueva, no suma")
	local f, fuente = R.Vigente(l, 5)
	exigir(f == 0.8 and fuente == "A", "vigente A")
	R.Poner(l, "B", 0.65, 8, 2, 3)
	f, fuente = R.Vigente(l, 5)
	exigir(f == 0.65 and fuente == "B", "la más fuerte (B)")
	f, fuente = R.Vigente(l, 9)
	exigir(f == 0.8 and fuente == "A" and #l == 1, "vence B, queda A")
	f, fuente = R.Vigente(l, 13)
	exigir(f == 1 and fuente == nil and #l == 0, "todo vencido")
	R.Poner(l, "C", 0.5, 10, 0, 7)
	R.Poner(l, "D", 0.5, 10, 0, 4)
	f, fuente = R.Vigente(l, 1)
	exigir(fuente == "D", "empate: la aplicada antes")
	R.Poner(l, "E", 0 / 0, 10, 0, 9)
	R.Poner(l, "E", -3, 10, 0, 9)
	f = R.Vigente(l, 1)
	exigir(f == 0 and l[#l].Fuente == "E", "NaN se ignora; negativo se acota a 0")
end)

prueba("chaman: cadena hasta cuatro distintos, al más cercano, sin repetir", function()
	local ini = { Id = 1, Pos = Vector3.new(0, 0, 0) }
	local c = {
		{ Id = 1, Pos = Vector3.new(0, 0, 0) },
		{ Id = 2, Pos = Vector3.new(5, 0, 0) },
		{ Id = 3, Pos = Vector3.new(9, 0, 0) },
		{ Id = 4, Pos = Vector3.new(14, 0, 0) },
		{ Id = 5, Pos = Vector3.new(18, 0, 0) },
		{ Id = 6, Pos = Vector3.new(100, 0, 0) },
	}
	local ids = R.Cadena(ini, c, 4, 10)
	exigir(#ids == 4 and ids[1] == 1 and ids[2] == 2 and ids[3] == 3 and ids[4] == 4, table.concat(ids, ","))
	ids = R.Cadena(ini, c, 10, 10)
	exigir(#ids == 5, "el lejano no entra (salto 10)")
	ids = R.Cadena(ini, { ini }, 4, 10)
	exigir(#ids == 1, "solo el inicial")
end)

prueba("chaman: Éxtasis castiga el intento de moverse con recarga interna por objetivo", function()
	exigir(R.SeMovio(Vector3.new(0, 0, 0), Vector3.new(2, 0, 0), 1.5), "2 studs: se movió")
	exigir(not R.SeMovio(Vector3.new(0, 0, 0), Vector3.new(0, 8, 0), 1.5), "solo vertical: no")
	exigir(not R.SeMovio(Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), 1.5), "1 stud: no")
	local h = {}
	exigir(R.Castigar(h, "a", 0, 2.5), "primera vez")
	exigir(not R.Castigar(h, "a", 1, 2.5), "dentro de la recarga interna")
	exigir(R.Castigar(h, "b", 1, 2.5), "otro objetivo, independiente")
	exigir(R.Castigar(h, "a", 2.5, 2.5), "pasada la recarga")
	-- Un objetivo que se mueve cada cuadro durante 6 s: a lo sumo 3 castigos.
	local hh, n = {}, 0
	for i = 0, 360 do
		if R.Castigar(hh, "x", i / 60, 2.5) then
			n += 1
		end
	end
	exigir(n == 3, `castigos en 6 s: {n}`)
end)

local function golpe(o)
	local g = {
		Modificado = 70,
		Factor = 0.7,
		Bloqueado = 0,
		Absorbido = 0,
		EscudoRestante = 0,
		AHp = 70,
		VidaAntes = 1000,
		Anulado = false,
	}
	for k, v in o or {} do
		g[k] = v
	end
	return g
end

prueba("chaman: Legado mide el daño evitado real (contrafáctico), no un porcentaje", function()
	exigir(math.abs(R.Evitado(golpe()) - 30) < 1e-9, "100 → 70: evitó 30")
	exigir(R.Evitado(golpe({ Factor = 1 })) == 0, "sin maldición: 0")
	exigir(R.Evitado(golpe({ Anulado = true })) == 0, "golpe anulado (parry, inmune): 0")
	-- Escudo que habría absorbido todo igual: la maldición no salvó vida.
	exigir(R.Evitado(golpe({ AHp = 0, Absorbido = 70, EscudoRestante = 200 })) == 0, "escudo sobrado: 0")
	-- Escudo parcial: sin maldición habría absorbido 80 y sacado 20; sacó 0.
	exigir(math.abs(R.Evitado(golpe({ AHp = 0, Absorbido = 70, EscudoRestante = 10 })) - 20) < 1e-9, "escudo parcial")
	-- Tope de vida: le quedaban 50; con maldición sacó 50 (murió), sin ella también.
	exigir(R.Evitado(golpe({ VidaAntes = 50, AHp = 50 })) == 0, "tope de vida")
	exigir(R.Evitado(golpe({ Modificado = 0 / 0 })) == 0 and R.Evitado(golpe({ Factor = 0 })) == 0, "inválidos: 0")
	exigir(R.Evitado(golpe({ Bloqueado = 100, AHp = 0 })) == 0, "bloqueo que habría parado todo")
end)

prueba("chaman: libro del Legado acredita una vez por golpe, con topes y sin recursión", function()
	local L = R.NuevoLibro()
	local topes = { Conversion = 0.5, TopeTotal = 100, TopeAliado = 60 }
	exigir(R.Acreditar(L, 1, 30, "a", topes) == 15, "30 evitado → 15 de escudo")
	exigir(R.Acreditar(L, 1, 30, "a", topes) == 0, "el mismo golpe no se cuenta dos veces")
	exigir(R.Acreditar(L, 2, 200, "a", topes) == 45, "tope por aliado 60")
	exigir(R.Acreditar(L, 3, 200, "a", topes) == 0, "aliado al tope")
	exigir(R.Acreditar(L, 4, 200, "b", topes) == 40, "tope total 100")
	exigir(R.Acreditar(L, 5, 200, "c", topes) == 0, "total al tope")
	exigir(L.Escudos == 100 and L.Escudos <= topes.TopeTotal, "nunca más del total")
	exigir(R.Acreditar(L, 6, 0, "d", topes) == 0 and R.Acreditar(L, 7, -5, "d", topes) == 0, "cero o negativo: nada")
	exigir(R.Acreditar(L, 8, 0 / 0, "d", topes) == 0, "NaN: nada")
end)

prueba("chaman: radio del Avatar y colocación finita al alcance", function()
	exigir(R.Radio(12, true, true) == 24 and R.Radio(12, true, false) == 12 and R.Radio(12, false, true) == 12, "radio")
	local o = Vector3.new(0, 0, 0)
	exigir(R.Colocable(o, Vector3.new(29, 40, 0), 30), "la altura no cuenta")
	exigir(not R.Colocable(o, Vector3.new(31, 0, 0), 30), "fuera de alcance")
	exigir(not R.Colocable(o, Vector3.new(0 / 0, 0, 0), 30), "NaN")
	exigir(not R.Colocable(o, Vector3.new(math.huge, 0, 0), 30), "infinito")
end)
