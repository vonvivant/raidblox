--!nocheck
-- Hito L.11 del Bardo (13/12): reembolsos seguros y cambio de clase.
--
-- La causa raíz: al cambiar de clase con la Danza de la Muerte en curso, el
-- corte llegaba DESPUÉS de que la clase, las estadísticas y el maná ya fueran
-- de la clase nueva (DataManager.SetClase → DatosCambiados → Recalcular →
-- atributo Clase → corte de la Danza), y `Reembolsar` sumaba el costo del
-- Bardo al recurso nuevo y borraba del perfil la recarga de 20 min. Además,
-- sin cobro anotado recalculaba un costo hipotético (maná gratis).
--
-- Partes reales: LibroCobros (anota, toma, decide) y ReglasBardo.ReembolsoCanal.
-- El resto es un MODELO del servidor, espejo de CombatManager.cobrar,
-- Reembolsar y cerrarClaseAnterior y del canal del Bardo; los contratos
-- estáticos atan ese cableado al código real. Nada de esto se ejecutó en
-- Roblox Studio.

local L = cargar("ReplicatedStorage/Modules/LibroCobros")
local R = cargar("ReplicatedStorage/Modules/ReglasBardo")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

local DANZA = "DanzaMuerteAcordes"
local habDanza
for _, h in ClassConfig.Clases.BardoBufon.Habilidades do
	if h.Id == DANZA then
		habDanza = h
	end
end
local COSTO = habDanza.CostoMana
local RECARGA = habDanza.Cooldown

------------------------------------------------------------------------
-- Modelo
------------------------------------------------------------------------

local function jugador(clase, manaMax)
	return {
		Clase = clase,
		Gen = 0,
		Mana = manaMax,
		ManaMax = manaMax,
		Cooldowns = {},
		Largos = {},
		Perfil = {},
		Libro = L.Nuevo(),
		Vivo = true,
		Conectado = true,
		Canal = nil,
		Casteo = nil,
		Ejecutadas = 0,
	}
end

local function cobrar(j, id, costo, recarga, t)
	j.Mana -= costo
	j.Cooldowns[id] = t + recarga
	if recarga >= ClassConfig.CooldownLargo then
		j.Largos[id] = t + recarga
		j.Perfil[id] = t + recarga
	end
	L.Anotar(j.Libro, id, costo, j.Clase, j.Gen, t + recarga, t)
end

local function reembolsar(j, id, t, seq)
	local cobro = L.Tomar(j.Libro, id, seq, t)
	local d = L.Decidir(cobro, j.Clase, j.Gen, j.Vivo, j.Conectado)
	if d ~= "Reembolsar" then
		return false, d
	end
	j.Mana = math.min(j.ManaMax, j.Mana + cobro.Costo)
	if L.EsSuRecarga(cobro, j.Cooldowns[id]) then
		j.Cooldowns[id] = nil
	end
	if L.EsSuRecarga(cobro, j.Largos[id]) then
		j.Largos[id] = nil
		j.Perfil[id] = nil
	end
	return true, d
end

local contador = 0
local function iniciarDanza(j, t, costo)
	cobrar(j, DANZA, costo or COSTO, RECARGA, t)
	contador += 1
	j.Canal = { Id = contador, Pulsos = 0, Cobro = L.Ultimo(j.Libro, DANZA) }
	return contador
end

local function cancelar(j, causa, t)
	local canal = j.Canal
	if not canal then
		return false
	end
	j.Canal = nil
	local efectiva = if not j.Conectado then "Desconexion" else causa
	if R.ReembolsoCanal(canal.Pulsos, efectiva) then
		return (reembolsar(j, DANZA, t, canal.Cobro))
	end
	return false
end

local function pulso(j, id, t)
	local canal = j.Canal
	if not canal or canal.Id ~= id then
		return "ignorado"
	end
	if j.Clase ~= "BardoBufon" then
		cancelar(j, "CambioClase", t)
		return "cortado"
	end
	canal.Pulsos += 1
	return "golpe"
end

local function morir(j)
	j.Vivo = false
	j.Canal = nil -- Murio: se corta sin reembolso
	j.Casteo = nil
end

-- cerrarClaseAnterior + SetClase + RecalcularJugador + ElegirClase.
local function cambiarClase(j, clase, manaMax, t)
	if j.Clase ~= clase then
		j.Gen += 1
		L.Vaciar(j.Libro)
		j.Casteo = nil
		if j.Canal then
			cancelar(j, "CambioClase", t)
		end
	end
	local fraccion = j.Mana / j.ManaMax
	j.Clase = clase
	j.ManaMax = manaMax
	j.Mana = manaMax * fraccion
	-- ElegirClase limpia las recargas cortas y restaura las largas vigentes.
	local nuevas = {}
	for id, hasta in j.Largos do
		if hasta > t then
			nuevas[id] = hasta
		end
	end
	j.Cooldowns = nuevas
end

local function bardo()
	local j = jugador("BardoBufon", 200)
	return j
end

------------------------------------------------------------------------
-- 1–2: cancelación manual
------------------------------------------------------------------------

prueba("L.11 1: cancelar a mano antes del primer pulso devuelve todo lo cobrado", function()
	local j = bardo()
	iniciarDanza(j, 0)
	exigir(j.Mana == 200 - COSTO and j.Perfil[DANZA] == RECARGA, "no se cobró")
	exigir(cancelar(j, "Manual", 0.5), "no reembolsó")
	exigir(j.Mana == 200, `maná {j.Mana}, tendría que volver a 200`)
	exigir(j.Cooldowns[DANZA] == nil and j.Perfil[DANZA] == nil, "la recarga no se devolvió")
end)

prueba("L.11 2: cancelar después del primer pulso no devuelve nada", function()
	local j = bardo()
	local id = iniciarDanza(j, 0)
	exigir(pulso(j, id, 1) == "golpe", "el pulso no golpeó")
	exigir(not cancelar(j, "Manual", 1.5), "reembolsó después de pegar")
	exigir(j.Mana == 200 - COSTO and j.Perfil[DANZA] == RECARGA, "tocó maná o recarga")
end)

------------------------------------------------------------------------
-- 3–6: cambio de clase
------------------------------------------------------------------------

for _, destino in { { "Mago", 300 }, { "Guerrero", 120 } } do
	local clase, maxNuevo = destino[1], destino[2]
	prueba(`L.11 3-4: de Bardo a {clase} antes del primer pulso: nada al recurso nuevo`, function()
		local j = bardo()
		local id = iniciarDanza(j, 0)
		local fraccion = j.Mana / j.ManaMax
		cambiarClase(j, clase, maxNuevo, 0.5)
		exigir(j.Canal == nil, "la Danza siguió en otra clase")
		exigir(j.Mana == maxNuevo * fraccion, `{clase} recibió maná del Bardo: {j.Mana}`)
		exigir(j.Perfil[DANZA] == RECARGA and j.Largos[DANZA] == RECARGA, "se perdió la recarga larga")
		exigir(pulso(j, id, 1) == "ignorado", "un pulso pendiente revivió la Danza")
		-- Un reembolso tardío de esa ejecución tampoco acredita nada.
		local ok, motivo = reembolsar(j, DANZA, 1, nil)
		exigir(not ok and motivo == "SinCobro", "un reembolso tardío pasó")
		exigir(j.Mana == maxNuevo * fraccion, "el reembolso tardío tocó el maná")
	end)
end

prueba("L.11 5: cambiar de clase en el segundo o tercer pulso", function()
	for pulsosAntes = 1, 2 do
		local j = bardo()
		local id = iniciarDanza(j, 0)
		for p = 1, pulsosAntes do
			pulso(j, id, p)
		end
		local antes = j.Mana / j.ManaMax
		cambiarClase(j, "Mago", 300, pulsosAntes + 0.5)
		exigir(j.Mana == 300 * antes, "acreditó algo al cambiar en un pulso intermedio")
		exigir(pulso(j, id, pulsosAntes + 1) == "ignorado", "siguió pulsando después del cambio")
		exigir(j.Perfil[DANZA] == RECARGA, "se perdió la recarga")
	end
end)

prueba("L.11 6: cambiar de clase y volver enseguida a Bardo no devuelve ni reactiva", function()
	local j = bardo()
	local id = iniciarDanza(j, 0)
	cambiarClase(j, "Mago", 300, 0.2)
	cambiarClase(j, "BardoBufon", 200, 0.3)
	exigir(j.Gen == 2, "la generación no subió dos veces")
	exigir(pulso(j, id, 1) == "ignorado", "la Danza vieja volvió a pulsar")
	exigir(j.Cooldowns[DANZA] == RECARGA, "volver a Bardo saltea la recarga de 20 min")
	local ok = reembolsar(j, DANZA, 0.4, nil)
	exigir(not ok, "se devolvió un cobro de antes de cambiar de clase")
	-- Aunque el libro no se hubiera vaciado, la generación lo bloquea.
	local libro = L.Nuevo()
	L.Anotar(libro, DANZA, COSTO, "BardoBufon", 0, RECARGA, 0)
	exigir(
		L.Decidir(L.Tomar(libro, DANZA, nil, 1), "BardoBufon", 2, true, true) == "OtraClase",
		"la generación no bloquea"
	)
end)

------------------------------------------------------------------------
-- 7–10: cancelaciones repetidas, muerte y desconexión
------------------------------------------------------------------------

prueba("L.11 7: dos cancelaciones seguidas devuelven una sola vez", function()
	local j = bardo()
	iniciarDanza(j, 0)
	exigir(cancelar(j, "Manual", 0.1), "la primera no reembolsó")
	exigir(not cancelar(j, "Manual", 0.15), "la segunda reembolsó otra vez")
	exigir(j.Mana == 200, `maná {j.Mana}: se devolvió de más`)
end)

prueba("L.11 8: cancelar y cambiar de clase en el mismo intervalo, en los dos órdenes", function()
	-- Primero el cambio: no queda Danza que cancelar.
	local a = bardo()
	iniciarDanza(a, 0)
	local f = a.Mana / a.ManaMax
	cambiarClase(a, "Mago", 300, 0.2)
	exigir(not cancelar(a, "Manual", 0.2), "canceló después del cambio")
	exigir(a.Mana == 300 * f, "acreditó al Mago")
	-- Primero la cancelación (siendo Bardo): se devuelve al Bardo, una vez.
	local b = bardo()
	iniciarDanza(b, 0)
	exigir(cancelar(b, "Manual", 0.2), "no devolvió siendo Bardo")
	exigir(b.Mana == 200, "no volvió todo al Bardo")
	cambiarClase(b, "Mago", 300, 0.2)
	exigir(b.Mana == 300, "el Mago no quedó lleno en proporción")
	exigir(not reembolsar(b, DANZA, 0.3, nil), "hubo un segundo reembolso")
end)

prueba("L.11 9: morir durante la Danza no devuelve nada", function()
	local j = bardo()
	iniciarDanza(j, 0)
	morir(j)
	exigir(not cancelar(j, "Manual", 0.5), "canceló una Danza de un muerto")
	local ok, motivo = reembolsar(j, DANZA, 0.5, nil)
	exigir(not ok and motivo == "Muerto", "devolvió a un muerto")
	exigir(j.Perfil[DANZA] == RECARGA, "morir borró la recarga")
end)

prueba("L.11 10: desconectarse durante la Danza no devuelve nada", function()
	local j = bardo()
	iniciarDanza(j, 0)
	j.Conectado = false
	exigir(not cancelar(j, "Manual", 0.5), "devolvió a un desconectado")
	exigir(j.Perfil[DANZA] == RECARGA, "la recarga persistida se borró al irse")
end)

------------------------------------------------------------------------
-- 11–15: libro de cobros
------------------------------------------------------------------------

prueba("L.11 11: reembolsar sin cobro anotado no da nada (sin costo hipotético)", function()
	local j = bardo()
	j.Mana = 50
	j.Cooldowns.Otra = 99
	local ok, motivo = reembolsar(j, DANZA, 0, nil)
	exigir(not ok and motivo == "SinCobro", "reembolsó sin cobro")
	exigir(j.Mana == 50 and j.Cooldowns.Otra == 99, "tocó maná o recargas sin cobro")
end)

prueba("L.11 12-13: con descuento se devuelve lo cobrado, aunque el descuento venza", function()
	local j = bardo()
	local conDescuento = math.floor(COSTO * 0.8)
	iniciarDanza(j, 0, conDescuento)
	-- El descuento vence: el reembolso NO recalcula con el costo lleno.
	exigir(cancelar(j, "Manual", 5), "no devolvió")
	exigir(j.Mana == 200, `maná {j.Mana}: se devolvió distinto de lo cobrado`)
	local k = bardo()
	k.Mana = 100
	iniciarDanza(k, 0, conDescuento)
	cancelar(k, "Manual", 0.1)
	exigir(k.Mana == 100, "devolvió más de lo descontado")
end)

prueba("L.11 14: la recarga larga persistida solo se borra si es la de esa ejecución", function()
	local j = bardo()
	iniciarDanza(j, 0)
	-- Otra ejecución (otro valor) pisó la recarga: el reembolso no la toca.
	j.Cooldowns[DANZA] = 5000
	j.Largos[DANZA] = 5000
	j.Perfil[DANZA] = 5000
	exigir(cancelar(j, "Manual", 0.1), "no devolvió el maná")
	exigir(j.Perfil[DANZA] == 5000 and j.Cooldowns[DANZA] == 5000, "borró la recarga de otra ejecución")
end)

prueba("L.11 15: una callback tardía de una Danza vieja no hace nada", function()
	local j = bardo()
	local vieja = iniciarDanza(j, 0)
	cancelar(j, "Manual", 0.1)
	j.Cooldowns[DANZA] = nil
	local nueva = iniciarDanza(j, 1)
	exigir(pulso(j, vieja, 1.5) == "ignorado", "el pulso viejo golpeó en la Danza nueva")
	exigir(j.Canal.Pulsos == 0 and j.Canal.Id == nueva, "el pulso viejo cambió la Danza nueva")
	-- Un reembolso atado al cobro viejo (ya devuelto) no devuelve el nuevo.
	local ok = reembolsar(j, DANZA, 1.6, 1)
	exigir(not ok and j.Mana == 200 - COSTO, "el número de un cobro viejo devolvió el nuevo")
end)

prueba("L.11 15b: los cobros vencen y el libro no crece sin tope", function()
	local libro = L.Nuevo()
	for i = 1, 20 do
		L.Anotar(libro, "X", 1, "A", 0, i, i)
	end
	exigir(#libro.Pendientes.X == L.MaximoPorHabilidad, "el libro crece sin tope")
	exigir(L.Tomar(libro, "X", nil, 20 + L.Vigencia + 1) == nil, "devolvió un cobro vencido")
	exigir(libro.Pendientes.X == nil, "lo vencido no se limpió")
end)

------------------------------------------------------------------------
-- 16: casteo común
------------------------------------------------------------------------

prueba("L.11 16: cambiar de clase durante un casteo común lo corta sin cobrar", function()
	local j = jugador("Mago", 300)
	j.Casteo = { Id = 7 }
	local antes = j.Mana
	cambiarClase(j, "Guerrero", 120, 0.5)
	exigir(j.Casteo == nil, "el casteo de la clase vieja siguió")
	-- Al vencer el casteo, completarlo exige que siga siendo el mismo.
	local function completar(id)
		if not j.Casteo or j.Casteo.Id ~= id then
			return false
		end
		j.Ejecutadas += 1
		return true
	end
	exigir(not completar(7), "se ejecutó una habilidad de la clase anterior")
	exigir(j.Mana == 120 * (antes / 300), "el casteo cortado cobró o devolvió algo")
end)

------------------------------------------------------------------------
-- 17: otras clases (el reembolso es de todos)
------------------------------------------------------------------------

prueba("L.11 17: Arquero, Summoner y NPC: una vez por cobro y sin tocar otra ejecución", function()
	-- Arquero: un disparo sale (A) y, 2 s después, otro falla (B) en el
	-- mismo cuadro de su cobro: se devuelve B (su costo y su recarga), no A.
	local a = jugador("Arquero", 150)
	cobrar(a, "Disparo", 10, 1.5, 0) -- A sale
	cobrar(a, "Disparo", 6, 1.5, 2) -- B, con descuento, falla
	exigir(reembolsar(a, "Disparo", 2, nil), "no devolvió el disparo que falló")
	exigir(a.Mana == 150 - 10, `devolvió el costo de otro disparo: maná {a.Mana}`)
	exigir(a.Cooldowns.Disparo == nil, "quedó la recarga de un disparo que no salió")
	-- Un segundo «devolver» de B: antes regalaba el costo de la ficha.
	exigir(reembolsar(a, "Disparo", 2.1, 2) == false, "devolvió dos veces el mismo disparo")
	exigir(a.Mana == 140, "el total devuelto superó lo cobrado")
	-- Summoner: la invocación paga y el dueño sigue Summoner: se devuelve.
	local s = jugador("Summoner", 180)
	cobrar(s, "Embestida", 15, 3, 0)
	exigir(reembolsar(s, "Embestida", 0.1, nil), "no devolvió a la invocación")
	-- NPC: sin clase ni generación, se devuelve igual.
	local libro = L.Nuevo()
	L.Anotar(libro, "Golpe", 5, nil, 0, 2, 0)
	exigir(
		L.Decidir(L.Tomar(libro, "Golpe", nil, 0.1), nil, 0, true, true) == "Reembolsar",
		"un NPC perdió su reembolso"
	)
	-- Política del canal: solo manual o interrupción, y solo sin pulsos.
	exigir(R.ReembolsoCanal(0, "Manual") and R.ReembolsoCanal(0, "Interrumpido"), "la política básica cambió")
	for _, causa in { "CambioClase", "Muerte", "Desconexion" } do
		exigir(not R.ReembolsoCanal(0, causa), `{causa} reembolsa`)
	end
	exigir(not R.ReembolsoCanal(1, "Manual"), "reembolsa después del primer pulso")
end)
