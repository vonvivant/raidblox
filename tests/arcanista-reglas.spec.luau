--!nocheck
local R = cargar("ReplicatedStorage/Modules/ReglasArcanista")

local function pedido(o)
	local p = {
		Nivel = 100,
		Bonos = nil,
		Descuento = nil,
		ReceptorArcanista = false,
		Sobrecarga = false,
		Emisor = 100000,
		Receptor = 0,
		ReceptorMax = 100000,
	}
	for k, v in o or {} do
		p[k] = v
	end
	return p
end

prueba("arcanista: volumen 1/50/100 por nivel y bonos que se suman sin tope", function()
	exigir(R.VolumenNominal(1) == 100, "nivel 1 = 1.00")
	exigir(R.VolumenNominal(50) == 5000, "nivel 50 = 50.00")
	exigir(R.VolumenNominal(100) == 10000, "nivel 100 = 100.00")
	exigir(R.VolumenNominal(100, { 25 }) == 12500, "+25 % = 125.00")
	exigir(R.VolumenNominal(100, { 10, 15 }) == 12500, "dos bonos se suman")
	exigir(R.VolumenNominal(100, { 900 }) == 100000, "+900 %: sin tope global")
	exigir(R.VolumenNominal(100, { 0 / 0, math.huge, 25 }) == 12500, "lo no finito se ignora")
	exigir(R.VolumenNominal(100, { -500 }) == 0, "nunca negativo")
	exigir(R.VolumenNominal(0 / 0) == 100 and R.VolumenNominal(-3) == 100, "nivel inválido = 1")
	exigir(R.VolumenNominal(7.9) == 700, "nivel entero")
end)

prueba("arcanista: costo 120 % normal, 80 % en Sobrecarga, Arcanista 120 % siempre", function()
	local r = R.Transferir(pedido())
	exigir(r.Resultado == "Entregado" and r.Entregado == 10000 and r.Costo == 12000, "normal 120 %")
	r = R.Transferir(pedido({ Sobrecarga = true }))
	exigir(r.Costo == 8000 and r.Entregado == 10000, "Sobrecarga 80 %")
	r = R.Transferir(pedido({ ReceptorArcanista = true, Sobrecarga = true }))
	exigir(r.Costo == 12000, "Arcanista con Sobrecarga: 120 %")
	r = R.Transferir(pedido({ ReceptorArcanista = true, Descuento = 50 }))
	exigir(r.Costo == 12000, "Arcanista con descuento de equipo: 120 %")
	r = R.Transferir(pedido({ ReceptorArcanista = true, Descuento = 99, Sobrecarga = true, Bonos = { 25 } }))
	exigir(r.Costo == 15000 and r.Entregado == 12500, "Arcanista: 120 % de 125")
	r = R.Transferir(pedido({ Descuento = 25 }))
	exigir(r.Costo == 9000, "equipo baja el 120 % normal: 1,2 × 0,75 = 0,9")
	r = R.Transferir(pedido({ Descuento = 25, Sobrecarga = true }))
	exigir(r.Costo == 8000, "el equipo no baja el 80 % de Sobrecarga")
	r = R.Transferir(pedido({ Descuento = 150 }))
	exigir(r.Costo > 0, "un descuento roto nunca da gratis")
	r = R.Transferir(pedido({ Descuento = 0 / 0 }))
	exigir(r.Costo == 12000, "descuento NaN = sin descuento")
	r = R.Transferir(pedido({ Descuento = -40 }))
	exigir(r.Costo == 12000, "descuento negativo no encarece")
end)

prueba("arcanista: receptor parcial, lleno y emisor sin maná", function()
	local r = R.Transferir(pedido({ Receptor = 97500, ReceptorMax = 100000 }))
	exigir(r.Entregado == 2500 and r.Costo == 3000 and r.Receptor == 100000, "solo lo que falta, costo sobre eso")
	r = R.Transferir(pedido({ Receptor = 100000, ReceptorMax = 100000 }))
	exigir(r.Resultado == "Lleno" and r.Entregado == 0 and r.Costo == 12000, "lleno: costo nominal íntegro")
	exigir(r.Emisor == 100000 - 12000 and r.Receptor == 100000, "lleno cobra y no entrega")
	r = R.Transferir(pedido({ Receptor = 100000, ReceptorMax = 100000, Emisor = 11999 }))
	exigir(r.Resultado == "SinMana" and r.Emisor == 11999, "lleno sin poder pagar: prevalece la falta de maná")
	r = R.Transferir(pedido({ Emisor = 11999 }))
	exigir(r.Resultado == "SinMana" and r.Emisor == 11999 and r.Receptor == 0, "sin maná: nada parcial")
	r = R.Transferir(pedido({ Emisor = 12000 }))
	exigir(r.Resultado == "Entregado" and r.Emisor == 0, "justo alcanza")
	r = R.Transferir(pedido({ Receptor = 150000, ReceptorMax = 100000 }))
	exigir(r.Resultado == "Lleno" and r.Receptor == 100000, "sobrellenado inicial se acota")
end)

prueba("arcanista: dos decimales y redondeo mitad hacia arriba reproducible", function()
	exigir(R.ACentesimas(1.005) == 101 and R.ACentesimas(1.004) == 100, "a centésimas")
	exigir(R.Costo(1, 1200) == 1 and R.Costo(5, 1200) == 6 and R.Costo(3, 800) == 2, "redondeo de costo")
	exigir(R.Costo(125, 1200) == 150 and R.Costo(1, 500) == 1, "mitad hacia arriba")
	local r = R.Transferir(pedido({ Nivel = 1, Receptor = 99999, ReceptorMax = 100000 }))
	exigir(r.Entregado == 1 and r.Costo == 1, "0.01 entregado cuesta 0.01 (redondeo)")
	r = R.Transferir(pedido({ Nivel = 3, Bonos = { 33 }, Receptor = 0 }))
	exigir(r.Entregado == 399 and r.Costo == 479, "3.99 entregado cuesta 4.79")
	exigir(R.DesdeCentesimas(479) == 4.79, "vuelta a número")
end)

prueba("arcanista: ningún ciclo de transferencias crea maná", function()
	-- Dos Arcanistas pasándose maná: cada vuelta pierde el 20 %.
	local a, b = 100000, 0
	for _ = 1, 20 do
		local r = R.Transferir(pedido({ ReceptorArcanista = true, Emisor = a, Receptor = b, Sobrecarga = true }))
		if r.Resultado ~= "Entregado" then
			break
		end
		a, b = r.Emisor, r.Receptor
		r = R.Transferir(pedido({ ReceptorArcanista = true, Emisor = b, Receptor = a, Sobrecarga = true }))
		if r.Resultado ~= "Entregado" then
			break
		end
		b, a = r.Emisor, r.Receptor
	end
	exigir(a + b < 100000, "el total baja siempre")
end)

local B = {
	SegundosCaminando = 90,
	PorAccion = 3,
	MaxAccionesPorSegundo = 2,
	GraciaInactividad = 10,
	DecaimientoPorSegundo = 2,
	VelocidadMinima = 4,
	FactorVelocidadMax = 1.4,
	SaltoMaximo = 12,
}

prueba("arcanista: 90 s a pie llenan, la Sobrecarga bloquea y vuelve a 0", function()
	local e = R.NuevaEnergia(0)
	local t = 0
	for _ = 1, 359 do
		t += 0.25
		R.PorMovimiento(e, B, R.SegundosMovimiento(B, 4, 0.25, 16, "Running", false), t)
	end
	exigir(e.Estado == "Cargando" and e.Valor > 9900, "casi lleno a los 89,75 s")
	t += 0.25
	R.PorMovimiento(e, B, 0.25, t)
	exigir(e.Estado == "Lista" and e.Valor == R.ENERGIA_MAX and R.Porcentaje(e) == 100, "lleno a los 90 s")
	exigir(R.Sumar(e, 500) == 0, "Lista no suma más")
	exigir(R.Decaer(e, B, 5, t + 100, false) == 0, "Lista no decae")
	exigir(R.Activar(e, t, 15), "se activa")
	exigir(not R.Activar(e, t + 1, 15), "no se superpone")
	exigir(R.Sumar(e, 500) == 0 and R.PorAccion(e, B, t + 1) == 0, "no acumula en Sobrecarga")
	exigir(R.EnSobrecarga(e, t + 14.9) and not R.Avanzar(e, t + 14.9), "dura 15 s")
	exigir(R.Avanzar(e, t + 15) and e.Valor == 0 and e.Estado == "Inactiva", "termina en 0 %")
	exigir(not R.Activar(e, t + 16, 15), "no se reactiva sin recargar")
end)

prueba("arcanista: lo que no carga energía", function()
	local e = R.NuevaEnergia(0)
	exigir(R.SegundosMovimiento(B, 4, 0.25, 16, "Running", true) == 0, "sentado (montura)")
	exigir(R.SegundosMovimiento(B, 40, 0.25, 16, "Running", false) == 0, "teletransporte")
	exigir(R.SegundosMovimiento(B, 7, 0.25, 16, "Running", false) == 0, "más rápido que lo permitido")
	exigir(R.SegundosMovimiento(B, 0.5, 0.25, 16, "Running", false) == 0, "quieto o empujoncito")
	exigir(R.SegundosMovimiento(B, 4, 0.25, 16, "Seated", false) == 0, "estado sentado")
	exigir(R.SegundosMovimiento(B, 4, 0.25, 16, "Physics", false) == 0, "arrastrado por física")
	exigir(R.SegundosMovimiento(B, 3, 0.25, 16, "Swimming", false) == 0.25, "nadar sí")
	exigir(R.SegundosMovimiento(B, 4, 0 / 0, 16, "Running", false) == 0, "tiempo inválido")
	exigir(R.PorMovimiento(e, B, 0, 1) == 0, "sin movimiento no suma")
end)

prueba("arcanista: acciones efectivas, tope por segundo y decaimiento fuera de combate", function()
	local e = R.NuevaEnergia(0)
	exigir(R.PorAccion(e, B, 1) == 300 and R.PorAccion(e, B, 1.2) == 300, "dos acciones")
	exigir(R.PorAccion(e, B, 1.5) == 0, "tercera en el mismo segundo no")
	exigir(R.PorAccion(e, B, 2.1) == 300, "nueva ventana")
	exigir(R.Decaer(e, B, 1, 5, false) == 0, "dentro de la gracia no decae")
	exigir(R.Decaer(e, B, 1, 20, true) == 0, "en combate no decae")
	exigir(math.abs(R.Decaer(e, B, 1, 20, false) - 200) < 1e-6, "fuera de combate e inactivo: 2 %/s")
	-- Solo con acciones llega al 100 % sin moverse.
	local q = R.NuevaEnergia(0)
	local t = 0
	while q.Estado ~= "Lista" and t < 1000 do
		t += 5
		R.PorAccion(q, B, t)
	end
	exigir(q.Estado == "Lista", "quieto con apoyo efectivo llega al 100 %")
	R.Reiniciar(q, t)
	exigir(q.Valor == 0 and q.Estado == "Inactiva", "reinicio (muerte, salida, clase)")
end)

prueba("arcanista: HoT de dos pulsos exactos y duración de Sobrecarga", function()
	local a, b = R.PulsosHoT(100, 0.25)
	exigir(a == 12 and b == 13 and a + b == 25, "25 % repartido en dos pulsos")
	a, b = R.PulsosHoT(80, 0.25)
	exigir(a == 10 and b == 10, "12,5 % cada uno")
	a, b = R.PulsosHoT(0 / 0, 0.25)
	exigir(a == 0 and b == 0, "cura inválida")
	exigir(R.DuracionSobrecarga(15) == 15 and R.DuracionSobrecarga(15, { 20 }) == 18, "15 s + %")
	exigir(R.DuracionSobrecarga(15, { -200 }) == 15, "nunca nula")
end)
