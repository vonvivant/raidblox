--!nocheck
-- El ciclo de vida de la invocación (CicloInvocacion, puro).

local C = cargar("ReplicatedStorage/Modules/CicloInvocacion")

local BLOQUEO = 3

prueba("ciclo: invocar, confirmar y quedar activa", function()
	local c = C.Nuevo()
	exigir(c.Estado == "None" and c.Generacion == 0, "arranca sin entidad")
	local g, saliente, motivo = C.Iniciar(c, "PHYSICAL", 10, BLOQUEO)
	exigir(g == 1 and saliente == nil and motivo == nil, "primera generación")
	exigir(c.Estado == "Summoning", "invocando")
	exigir(not C.Activa(c), "todavía no está activa")
	exigir(C.Confirmar(c, g), "confirma su generación")
	exigir(C.Activa(c) and c.Arquetipo == "PHYSICAL", "activa y física")
end)

prueba("ciclo: una operación a la vez", function()
	local c = C.Nuevo()
	local g = C.Iniciar(c, "PHYSICAL", 0, BLOQUEO)
	local otra, _, motivo = C.Iniciar(c, "MAGICAL", 100, BLOQUEO)
	exigir(otra == nil and motivo == "OCUPADO", "no se apila una segunda invocación")
	local r, m2 = C.Retirar(c)
	exigir(r == nil and m2 == "OCUPADO", "no se retira lo que se está armando")
	exigir(c.Generacion == g, "el rechazo no toca la generación")
end)

prueba("ciclo: el bloqueo de reemplazo es compartido entre arquetipos", function()
	local c = C.Nuevo()
	C.Confirmar(c, (C.Iniciar(c, "PHYSICAL", 0, BLOQUEO)))
	local g, _, motivo = C.Iniciar(c, "MAGICAL", 2.9, BLOQUEO)
	exigir(g == nil and motivo == "BLOQUEADO", "alternar no burla la recarga")
	g = C.Iniciar(c, "MAGICAL", 3, BLOQUEO)
	exigir(g == 2, "a los 3 s sí")
end)

prueba("ciclo: invocar la misma no hace nada", function()
	local c = C.Nuevo()
	C.Confirmar(c, (C.Iniciar(c, "BUFFER", 0, BLOQUEO)))
	local g, _, motivo = C.Iniciar(c, "BUFFER", 50, BLOQUEO)
	exigir(g == nil and motivo == "MISMO", "misma entidad")
	exigir(c.Generacion == 1 and C.Activa(c), "sigue la misma")
end)

prueba("ciclo: reemplazo devuelve la saliente y numera hacia adelante", function()
	local c = C.Nuevo()
	local g1 = C.Iniciar(c, "PHYSICAL", 0, BLOQUEO)
	C.Confirmar(c, g1)
	local g2, saliente = C.Iniciar(c, "DEBUFFER", 5, BLOQUEO)
	exigir(g2 == g1 + 1 and saliente == g1, "la saliente es la anterior")
	exigir(c.Estado == "Replacing", "reemplazando")
	exigir(not C.Vigente(c, g1), "la saliente ya no es vigente")
	exigir(not C.Morir(c, g1), "la muerte de la saliente no toca nada")
	exigir(C.Confirmar(c, g2) and c.Arquetipo == "DEBUFFER", "queda la nueva")
end)

prueba("ciclo: lo que llega tarde de una generación vieja se descarta", function()
	local c = C.Nuevo()
	local g1 = C.Iniciar(c, "PHYSICAL", 0, BLOQUEO)
	local cortadas = C.Cortar(c) -- el dueño murió mientras se armaba
	exigir(#cortadas == 1 and cortadas[1] == g1, "corta la que se armaba")
	exigir(not C.Confirmar(c, g1), "el modelo que termina tarde no revive")
	exigir(c.Estado == "None", "sin entidad")
	exigir(C.Fallar(c, g1) == false, "ni reembolsa una generación obsoleta")
	local g2 = C.Iniciar(c, "PHYSICAL", 10, BLOQUEO)
	exigir(g2 > g1 + 0, "la siguiente es nueva")
	exigir(not C.Confirmar(c, g1), "la vieja sigue sin valer")
	exigir(C.Confirmar(c, g2), "la nueva sí")
end)

prueba("ciclo: el reembolso es idempotente", function()
	local c = C.Nuevo()
	local g = C.Iniciar(c, "MAGICAL", 0, BLOQUEO)
	exigir(C.Fallar(c, g) == true, "el primer fallo reembolsa")
	exigir(C.Fallar(c, g) == false, "el segundo no")
	exigir(C.Reembolsar(c, g) == false, "ni a mano")
	exigir(c.Estado == "None" and c.BloqueoHasta == 0, "fallo sin bloqueo")
	exigir(C.Reembolsar(c, 0) == false, "la generación 0 no existe")
end)

prueba("ciclo: muerte y retirada terminan en None", function()
	local c = C.Nuevo()
	local g = C.Iniciar(c, "PHYSICAL", 0, BLOQUEO)
	C.Confirmar(c, g)
	exigir(C.Morir(c, g), "muere la vigente")
	exigir(not C.Morir(c, g), "no muere dos veces")
	exigir(C.Terminar(c, g) and c.Estado == "None", "limpia")
	local g2 = C.Iniciar(c, "MAGICAL", 10, BLOQUEO)
	C.Confirmar(c, g2)
	local r = C.Retirar(c)
	exigir(r == g2 and c.Estado == "Dismissing", "retirando")
	exigir(C.Terminar(c, g2) and c.Estado == "None", "retirada")
	local _, motivo = C.Retirar(c)
	exigir(motivo == "SIN_ENTIDAD", "no hay nada que retirar")
end)

prueba("ciclo: destruir es final", function()
	local c = C.Nuevo()
	local g = C.Iniciar(c, "BUFFER", 0, BLOQUEO)
	C.Confirmar(c, g)
	local lista = C.Destruir(c)
	exigir(#lista == 1 and lista[1] == g, "destruye la activa")
	exigir(c.Estado == "Destroyed", "destruido")
	local g2, _, motivo = C.Iniciar(c, "BUFFER", 100, BLOQUEO)
	exigir(g2 == nil and motivo == "DESTRUIDO", "no se reabre")
	exigir(not C.Confirmar(c, g), "nada revive")
	exigir(#C.Destruir(c) == 0, "destruir dos veces no devuelve nada")
	exigir(#C.Cortar(c) == 0, "cortar un destruido no hace nada")
end)

prueba("ciclo: la generación solo crece", function()
	local c = C.Nuevo()
	local anterior = 0
	for i = 1, 20 do
		local arq = if i % 2 == 0 then "PHYSICAL" else "MAGICAL"
		local g = C.Iniciar(c, arq, i * 10, BLOQUEO)
		if g then
			if i % 3 == 0 then
				C.Fallar(c, g)
			elseif i % 5 == 0 then
				C.Cortar(c)
			else
				C.Confirmar(c, g)
			end
		end
		exigir(c.Generacion >= anterior, `retrocedió en la vuelta {i}`)
		anterior = c.Generacion
	end
end)

prueba("ciclo: PuedeIniciar dice lo mismo que Iniciar y no cambia nada", function()
	local c = C.Nuevo()
	exigir(C.PuedeIniciar(c, "PHYSICAL", 0) == nil, "libre")
	exigir(c.Generacion == 0 and c.Estado == "None", "no cambió nada")
	local g = C.Iniciar(c, "PHYSICAL", 0, BLOQUEO)
	exigir(C.PuedeIniciar(c, "MAGICAL", 0) == "OCUPADO", "ocupado")
	C.Confirmar(c, g)
	exigir(C.PuedeIniciar(c, "MAGICAL", 1) == "BLOQUEADO", "bloqueado")
	exigir(C.PuedeIniciar(c, "PHYSICAL", 10) == "MISMO", "misma")
	exigir(C.PuedeIniciar(c, "MAGICAL", 10) == nil, "otra, pasado el bloqueo")
	C.Destruir(c)
	exigir(C.PuedeIniciar(c, "MAGICAL", 10) == "DESTRUIDO", "destruido")
end)
