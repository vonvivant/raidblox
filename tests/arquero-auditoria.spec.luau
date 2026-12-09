--!nocheck
-- Arquero, hito G: auditoría de las 30 habilidades contra los valores del
-- documento (los que recoge la matriz de docs/arquero.md §2 y §3).
--
-- Una fila por habilidad: categoría, recarga, arma, munición y la mecánica o
-- el número que la define. Si alguien cambia un valor aprobado, falla acá.
-- Esto es catálogo: que el manager lo haga lo fijan las pruebas puras de
-- cada mecánica y los contratos; que se vea en Roblox, Studio (pendiente).

local A = cargar("ReplicatedStorage/Configs/ArqueroConfig")
local BAL = A.Balance

local porNumero = {}
for _, h in A.Habilidades do
	porNumero[h.Numero] = h
end

local function efecto(h, tipo, elemento)
	for _, e in h.Efectos do
		if e.Tipo == tipo and (elemento == nil or e.Elemento == elemento) then
			return e
		end
	end
	return nil
end

local RECARGA = { [1] = { 2, 3 }, [2] = { 120, 120 }, [3] = { 600, 600 }, [4] = { 1200, 1200 } }

prueba("auditoría: 30 habilidades numeradas 1 a 30 con su ref", function()
	for n = 1, 30 do
		local h = porNumero[n]
		exigir(h, `falta la {n}`)
		exigir(h.Ref == string.format("ARCHER_%03d", n), `{n}: ref {h.Ref}`)
	end
end)

prueba("auditoría: categoría por bloque de ocho/seis y recarga del documento", function()
	for n = 1, 30 do
		local h = porNumero[n]
		local cat = if n <= 8 then 1 elseif n <= 16 then 2 elseif n <= 24 then 3 else 4
		exigir(h.Categoria == cat, `{h.Id}: categoría {h.Categoria}`)
		local r = RECARGA[cat]
		exigir(h.Cooldown >= r[1] and h.Cooldown <= r[2], `{h.Id}: recarga {h.Cooldown}`)
		if cat >= 2 then
			exigir(h.RecargaExacta == true, `{h.Id}: recarga exacta (sin prisa ni talentos)`)
		end
	end
end)

prueba("auditoría: toda habilidad con flecha exige arco/ballesta y cobra munición", function()
	for _, h in A.Habilidades do
		if h.Balistica then
			exigir(h.RequiereArma ~= nil, `{h.Id}: sin arma`)
			exigir((h.Balistica.Municion or 0) >= 1, `{h.Id}: sin munición`)
		end
		if h.Zona and h.Zona.Municion then
			exigir(h.RequiereArma ~= nil, `{h.Id}: zona con flechas sin arma`)
		end
	end
end)

prueba("auditoría: ninguna cobra sin mecánica de servidor (efectos, especial o zona)", function()
	for _, h in A.Habilidades do
		exigir(#h.Efectos > 0 or h.Especial ~= nil or h.Zona ~= nil, `{h.Id}`)
		exigir(not h.Deshabilitada, `{h.Id} deshabilitada`)
	end
end)

-- Valores que definen cada habilidad (documento → catálogo).
local FILAS = {
	[1] = function(h)
		return h.AtaqueBasico and h.Balistica.Municion == 1 and h.Especial == "Disparo"
	end,
	[2] = function(h)
		return h.Especial == "Voltereta" and BAL.Voltereta.Distancia == 5
	end,
	[3] = function(h)
		local r = efecto(h, "Ralentizar")
		return r and r.Porcentaje == 40 and r.Duracion == 3
	end,
	[4] = function(h)
		local t = h.Balistica.Tension
		return t and t.Minima == 0.8 and h.Balistica.MovilEnTension == false
	end,
	[5] = function(h)
		return h.Balistica.Penetracion == 1 -- dos enemigos
	end,
	[6] = function(h)
		return h.Balistica.Empuje == 4
	end,
	[7] = function(h)
		local b = h.Balistica
		return b.Proyectiles == 3 and b.Abanico == 30 and b.Municion == 3
	end,
	[8] = function(h)
		return h.Especial == "InstintoCazador" and BAL.Instinto.Duracion == 6 and BAL.Instinto.Factor == 1.2
	end,
	[9] = function(h)
		local q = efecto(h, "DanioTiempo")
		return h.Balistica.Explosion.Radio == 6 and efecto(h, "Danio", "Fuego") ~= nil and q and q.Duracion == 4
	end,
	[10] = function(h)
		local T = BAL.Trampa
		return h.Especial == "TrampaRedRaiz" and T.Inmovilizar == 4 and T.Max == 2 and T.Duracion == 90
	end,
	[11] = function(h)
		local i = efecto(h, "Inmovilizar")
		return i and i.Duracion == 3 and efecto(h, "Danio", "Hielo") ~= nil and not efecto(h, "Aturdir")
	end,
	[12] = function(h)
		local r = h.Balistica.Rafaga
		return r and r.Cantidad == 5 and r.Intervalo == 0.2 and h.Balistica.Municion == 5
	end,
	[13] = function(h)
		local v = efecto(h, "DanioTiempo")
		return v and v.Duracion == 8
	end,
	[14] = function(h)
		return h.Especial == "SaltoPendulo" and h.Rango == 35
	end,
	[15] = function(h)
		local b = efecto(h, "Bono")
		return b and b.Stat == "Critico" and b.Puntos == 35 and b.Duracion == 10
	end,
	[16] = function(h)
		local s = efecto(h, "Silenciar")
		return efecto(h, "Interrumpir") ~= nil and s and s.Duracion == 3
	end,
	[17] = function(h)
		local z = h.Zona
		return z and z.Duracion == 6 and z.Intervalo == 1 and z.MaxImpactos == 6
	end,
	[18] = function(h)
		local b = h.Balistica
		return h.TiempoCasteo == 1.2 and b.Penetracion == 8 and b.FactorVelocidad == 2 and b.Atravesar == true
	end,
	[19] = function(h)
		local c = h.Balistica.Cadena
		local a = efecto(h, "Aturdir")
		return c
			and c.Total == 5
			and c.Radio == 12
			and efecto(h, "Danio", "Electrico") ~= nil
			and a
			and a.Duracion == 0.75
	end,
	[20] = function(h)
		return h.Especial == "MuroEstacas" and BAL.Muro.Duracion == 10
	end,
	[21] = function(h)
		return h.Especial == "ConcentracionZen" and BAL.Zen.Duracion == 4 and BAL.Zen.FactorRecarga == 0.5
	end,
	[22] = function(h)
		local g = h.Balistica.Guiado
		return g and g.Giro == 240
	end,
	[23] = function(h)
		local m = h.Balistica.Marca
		return h.Balistica.SoloJefes and m and m.Duracion == 12 and m.Bono == 0.15
	end,
	[24] = function(h)
		local d = efecto(h, "Desarmar")
		return d and d.Duracion == 3
	end,
	[25] = function(h)
		local z = h.Zona
		return h.Radio == 30 and z.Duracion == 20 and z.MaxObjetivos == 25 and z.MaxImpactos == 10
	end,
	[26] = function(h)
		local e = h.Balistica.Ejecucion
		return h.TiempoCasteo == 1.5 and h.Rango == 100 and e and e.Rango == "Elite" and e.Umbral == 0.10
	end,
	[27] = function(h)
		return h.Especial == "DominioDistancia" and h.Radio == 8 and BAL.Dominio.Duracion == 12
	end,
	[28] = function(h)
		return h.Radio == 25
			and h.Cono == 50
			and efecto(h, "Danio", "Fuego") ~= nil
			and efecto(h, "Danio", "Hielo") ~= nil
			and efecto(h, "Danio", "Electrico") ~= nil
	end,
	[29] = function(h)
		return h.Especial == "OjoCazaDioses" and BAL.OjoCazaDioses.Duracion == 15
	end,
	[30] = function(h)
		local L = BAL.Legado
		return h.Especial == "LegadoBosque"
			and L.Ventana == 15
			and L.Distancias[1] == 30
			and L.Invisibilidad == 5
			and L.Vida == 1
	end,
}

prueba("auditoría: cada habilidad conserva los valores aprobados", function()
	local malas = {}
	for n = 1, 30 do
		local h = porNumero[n]
		local ok, si = pcall(FILAS[n], h)
		if not (ok and si) then
			table.insert(malas, `{n} {h.Id}{if ok then "" else " (" .. tostring(si) .. ")"}`)
		end
	end
	exigir(#malas == 0, `valores distintos de los aprobados: {table.concat(malas, "; ")}`)
end)
