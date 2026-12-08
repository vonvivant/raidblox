--!nocheck
-- El catálogo del Asesino contra el documento maestro.
--
-- El documento dice "conservar los nombres, calidades, categorías,
-- porcentajes, distancias y duraciones originales". Esta prueba los tiene
-- escritos a mano, copiados del documento, y los compara uno por uno con
-- AsesinoConfig. Si alguien cambia un nombre, una calidad o una duración en la
-- config, esto falla: la config no puede alejarse del documento sin que se
-- note.

local A = cargar("ReplicatedStorage/Configs/AsesinoConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

-- { Numero, Id, Nombre exacto, Calidad, Categoria } del documento, en orden.
local DOCUMENTO = {
	{ 1, "EstocadaRapida", "Estocada Rápida", "Comun", 1 },
	{ 2, "GolpeBajo", "Golpe Bajo (Slow)", "Comun", 1 },
	{ 3, "PasoSombra", "Paso Sombra (Micro-Teleport)", "Inusual", 1 },
	{ 4, "CorteVenenoso", "Corte Venenoso (DoT)", "Inusual", 1 },
	{ 5, "PosturaEvasiva", "Postura Evasiva", "Comun", 1 },
	{ 6, "ArrojadizaDaga", "Arrojadiza de Daga", "Comun", 1 },
	{ 7, "GolpePuntosVitales", "Golpe en los Puntos Vitales", "Inusual", 1 },
	{ 8, "ReflejoVeloz", "Reflejo Veloz", "Comun", 1 },
	{ 9, "DesbloqueoMaestro", "UNLOCK (Desbloqueo Maestro de Mazmorra)", "Rara", 2 },
	{ 10, "DesarmeTactico", "UNTRAP (Desarme Táctico de Trampas)", "Rara", 2 },
	{ 11, "ToxinaParalizante", "Inyección de Toxina Paralizante", "Rara", 2 },
	{ 12, "CorteTendon", "Corte de Tendón (Inmovilización)", "Rara", 2 },
	{ 13, "BombaHumoTactica", "Bomba de Humo Táctica (Ceguera AoE)", "Rara", 2 },
	{ 14, "DobleDagaGiratoria", "Doble Daga Giratoria (AoE Menor)", "Rara", 2 },
	{ 15, "PozoAcidoCorrosivo", "Pozo de Ácido Corrosivo", "Rara", 2 },
	{ 16, "InstintoAsesino", "Instinto Asesino", "Rara", 2 },
	{ 17, "Vanish", "VANISH (Invisibilidad de Combate)", "Epica", 3 },
	{ 18, "EjecucionSombria", "Ejecución Sombría (Daño Crítico Masivo)", "Epica", 3 },
	{ 19, "TormentaCuchillasVenenosas", "Tormenta de Cuchillas Venenosas", "Epica", 3 },
	{ 20, "MantoSombras", "Manto de Sombras (Inmunidad Parcial)", "Epica", 3 },
	{ 21, "AsesinatoCadena", "Asesinato en Cadena (Dash Letal)", "Epica", 3 },
	{ 22, "SifonVidaOscuro", "Sifón de Vida Oscuro (Robo de Vida)", "Epica", 3 },
	{ 23, "CriptoAnalisis", "Cripto-Análisis (Desarme de Élite)", "Epica", 3 },
	{ 24, "SombraPersistente", "Sombra Persistente (Clon Distractor)", "Epica", 3 },
	{ 25, "DanzaSombrasSuprema", "DANZA DE SOMBRAS SUPREMA (Transformación Letal)", "Legendaria", 4 },
	{ 26, "AsesinatoEclipse", "ASESINATO ECLIPSE (El Fin del Objetivo)", "Legendaria", 4 },
	{ 27, "CampoEjecucionOculto", "CAMPO DE EJECUCIÓN OCULTO", "Legendaria", 4 },
	{ 28, "FestinMilVenenos", "El Festín de los Mil Venenos", "Legendaria", 4 },
	{ 29, "DominioSilencioAbsoluto", "Dominio del Silencio Absoluto", "Legendaria", 4 },
	{ 30, "LegadoAsesino", "El Legado del Asesino (Resurgimiento Umbrío)", "Legendaria", 4 },
}

local function buscar(id: string)
	for _, h in A.Habilidades do
		if h.Id == id then
			return h
		end
	end
	return nil
end

local function efecto(h, tipo: string)
	for _, e in h.Efectos do
		if e.Tipo == tipo then
			return e
		end
	end
	return nil
end

prueba("asesino: exactamente 30, en el orden y con los nombres del documento", function()
	exigir(#A.Habilidades == 30, `hay {#A.Habilidades} habilidades, tienen que ser 30`)
	for i, fila in DOCUMENTO do
		local h = A.Habilidades[i]
		exigir(h ~= nil, `falta la habilidad {i}`)
		exigir(h.Numero == fila[1], `la posición {i} tiene Numero {h.Numero}, tendría que ser {fila[1]}`)
		exigir(h.Id == fila[2], `la habilidad {i} es {h.Id}, tendría que ser {fila[2]}`)
		exigir(h.Nombre == fila[3], `{h.Id} se llama "{h.Nombre}" y el documento dice "{fila[3]}"`)
		exigir(h.Calidad == fila[4], `{h.Id} es {h.Calidad} y el documento dice {fila[4]}`)
		exigir(h.Categoria == fila[5], `{h.Id} está en la categoría {h.Categoria} y el documento dice {fila[5]}`)
	end
end)

prueba("asesino: ocho, ocho, ocho y seis por categoría", function()
	local cuenta = { 0, 0, 0, 0 }
	for _, h in A.Habilidades do
		cuenta[h.Categoria] += 1
	end
	exigir(
		cuenta[1] == 8 and cuenta[2] == 8 and cuenta[3] == 8 and cuenta[4] == 6,
		`hay {cuenta[1]}/{cuenta[2]}/{cuenta[3]}/{cuenta[4]}, el documento pide 8/8/8/6`
	)
end)

prueba("asesino: las recargas del documento (Cat I 2-3 s, II 120, III 600, IV 1200)", function()
	local exacta = { [2] = 120, [3] = 600, [4] = 1200 }
	for _, h in A.Habilidades do
		if h.Categoria == 1 then
			exigir(h.Cooldown >= 2 and h.Cooldown <= 3, `{h.Id} recarga en {h.Cooldown} s y la Cat I es de 2 a 3 s`)
		else
			exigir(
				h.Cooldown == exacta[h.Categoria],
				`{h.Id} recarga en {h.Cooldown} s y el documento dice exactamente {exacta[h.Categoria]} s`
			)
		end
	end
end)

prueba("asesino: las duraciones, porcentajes y distancias del documento", function()
	local slow = efecto(buscar("GolpeBajo"), "Ralentizar")
	exigir(slow and slow.Porcentaje == 35 and slow.Duracion == 3, "Golpe Bajo: -35 % durante 3 s")
	local veneno = efecto(buscar("CorteVenenoso"), "DanioTiempo")
	exigir(veneno and veneno.Duracion == 6 and veneno.Veneno ~= nil, "Corte Venenoso: veneno tipado de 6 s")
	local esquiva = efecto(buscar("PosturaEvasiva"), "Bono")
	exigir(
		esquiva and esquiva.Stat == "Esquiva" and esquiva.Puntos == 20 and esquiva.Duracion == 4,
		"Postura Evasiva: +20 pp de esquiva durante 4 s"
	)
	exigir(efecto(buscar("ArrojadizaDaga"), "Interrumpir") ~= nil, "Arrojadiza de Daga interrumpe")
	local paralisis = efecto(buscar("ToxinaParalizante"), "Aturdir")
	exigir(paralisis and paralisis.Duracion == 3, "Toxina Paralizante: 3 s")
	local raiz = efecto(buscar("CorteTendon"), "Inmovilizar")
	exigir(raiz and raiz.Duracion == 4, "Corte de Tendón: 4 s")
	local humo = buscar("BombaHumoTactica")
	exigir(humo.Radio == 8 and efecto(humo, "Cegar") ~= nil, "Bomba de Humo: ceguera en 8 studs")
	local instinto = efecto(buscar("InstintoAsesino"), "Bono")
	exigir(
		instinto and instinto.Stat == "Critico" and instinto.Puntos == 30 and instinto.Duracion == 8,
		"Instinto Asesino: +30 % de crítico durante 8 s"
	)
	local vanish = efecto(buscar("Vanish"), "Invisible")
	exigir(vanish and vanish.Duracion == 6, "Vanish: 6 s")
	exigir(buscar("EjecucionSombria").MultiplicadorEspalda == 3, "Ejecución Sombría: x3 por la espalda")
	local manto = efecto(buscar("MantoSombras"), "Reduccion")
	exigir(manto and manto.Porcentaje == 50 and manto.Duracion == 8, "Manto de Sombras: 50 % durante 8 s")
	local silencio = efecto(buscar("DominioSilencioAbsoluto"), "Silenciar")
	exigir(silencio and silencio.Duracion == 12, "Silencio Absoluto: 12 s")
	exigir(efecto(buscar("DominioSilencioAbsoluto"), "Interrumpir") ~= nil, "Silencio Absoluto también interrumpe")
	exigir(A.Balance.PasoSombra.Distancia == 6, "Paso Sombra: 6 studs detrás")
	exigir(A.Balance.Desarme.Radio == 15, "UNTRAP: radio de 15 studs")
	exigir(A.Balance.Cadena.Objetivos == 3, "Asesinato en Cadena: hasta tres enemigos")
	exigir(A.Balance.Sifon.Fraccion == 0.5, "Sifón: 50 %")
	exigir(A.Balance.Legado.VidaRecuperada == 0.5, "Legado: recupera 50 %")
	exigir(A.Balance.Combos.Maximo == 5, "combos: máximo 5")
	exigir(A.Balance.Combos.Expiracion == 10, "combos: 10 s sin generar")
	exigir(A.Balance.UmbralEspalda == -0.5, "espalda: producto punto menor que -0.5")
end)

prueba("asesino: ningún id choca con el de otra clase", function()
	local vistos: { [string]: string } = {}
	for claseId, def in ClassConfig.Clases do
		for _, h in def.Habilidades do
			exigir(vistos[h.Id] == nil, `{h.Id} está en {claseId} y en {tostring(vistos[h.Id])}`)
			vistos[h.Id] = claseId
		end
	end
end)

prueba("asesino: la clase usa este catálogo, con cuatro barras y sus categorías", function()
	local def = ClassConfig.Clases.Asesino
	exigir(def.Habilidades == A.Habilidades, "ClassConfig.Asesino no usa AsesinoConfig.Habilidades")
	exigir(def.Barras == 4, "el Asesino tiene que tener 4 barras")
	exigir(#ClassConfig.Categorias("Asesino") == 4, "el Asesino tiene que tener 4 categorías")
	exigir(def.MultiplicadorEspalda ~= nil, "el Asesino conserva su multiplicador de espalda de clase")
end)

prueba("asesino: las cuatro habilidades viejas salieron del catálogo", function()
	for _, viejo in { "Punalada", "Veneno", "Sombras", "Ejecucion" } do
		exigir(buscar(viejo) == nil, `{viejo} sigue en el catálogo del Asesino`)
	end
end)

prueba("asesino: los costos de maná son números razonables y configurables", function()
	for _, h in A.Habilidades do
		exigir(
			type(h.CostoMana) == "number" and h.CostoMana >= 0 and h.CostoMana <= 60,
			`{h.Id} cuesta {tostring(h.CostoMana)}`
		)
	end
end)

prueba("asesino: las pendientes son ids del catálogo y se rechazan con motivo", function()
	for id in A.Pendientes do
		local h = buscar(id)
		exigir(h ~= nil, `Pendientes nombra a {id}, que no está en el catálogo`)
		exigir(
			type(h.Deshabilitada) == "string" and #h.Deshabilitada > 0,
			`{id} está pendiente pero el servidor no la rechazaría`
		)
	end
	for _, h in A.Habilidades do
		if not A.Pendientes[h.Id] then
			exigir(h.Deshabilitada == nil, `{h.Id} no está pendiente pero quedó deshabilitada`)
		end
	end
end)

prueba("asesino: las de daga piden daga, y las de utilidad no rompen el sigilo", function()
	for _, h in A.Habilidades do
		if h.RequiereArma then
			for _, tipo in h.RequiereArma do
				exigir(tipo == "Daga" or tipo == "DagaDoble", `{h.Id} pide un arma {tipo}`)
			end
		end
	end
	for _, id in { "PasoSombra", "DesbloqueoMaestro", "DesarmeTactico", "ReflejoVeloz", "Vanish" } do
		exigir(buscar(id).RompeSigilo == false, `{id} no debería romper el sigilo`)
	end
	exigir(buscar("DesbloqueoMaestro").CobroDiferido == true, "UNLOCK cobra al abrir, no al intentar")
end)

prueba("asesino: hito 2 habilitado con su contrato de combos", function()
	for _, id in
		{
			"EstocadaRapida",
			"PasoSombra",
			"ArrojadizaDaga",
			"GolpePuntosVitales",
			"CorteTendon",
			"DobleDagaGiratoria",
			"EjecucionSombria",
		}
	do
		exigir(A.Pendientes[id] == nil, `{id} es del hito 2 y sigue pendiente`)
	end
	local e = buscar("EstocadaRapida")
	exigir(e.GeneraCombo == 1 and e.ComboEspalda == 1, "Estocada: 1 combo, 2 por la espalda")
	local g = buscar("GolpePuntosVitales")
	exigir(g.ConsumeCombo and g.ConsumeCombo.PorPunto == 0.4, "Puntos Vitales: +40 % por punto")
	exigir(g.Especial == "PuntosVitales", "Puntos Vitales exige combos en su Puede")
	exigir(buscar("EjecucionSombria").MultiplicadorEspalda == 3, "Ejecución: x3 por la espalda")
	exigir(A.Balance.Combos.Maximo == 5, "tope de 5 combos")
end)

prueba("asesino: hito 3 habilitado con su contrato", function()
	for _, id in
		{
			"GolpeBajo",
			"CorteVenenoso",
			"PosturaEvasiva",
			"ReflejoVeloz",
			"ToxinaParalizante",
			"BombaHumoTactica",
			"PozoAcidoCorrosivo",
			"InstintoAsesino",
			"Vanish",
			"TormentaCuchillasVenenosas",
		}
	do
		exigir(A.Pendientes[id] == nil, `{id} es del hito 3 y sigue pendiente`)
	end
	local v = efecto(buscar("Vanish"), "Invisible")
	exigir(v.Modo == "Vanish" and v.Indetectable == true, "Vanish: invisibilidad con nombre e indetectable")
	exigir(v.AmenazaJefe == 0.5, "Vanish: los jefes se quedan con la mitad de la amenaza")
	exigir(buscar("ToxinaParalizante").Especial == "ToxinaParalizante", "Toxina rechaza jefes y élites en su Puede")
	exigir(buscar("PosturaEvasiva").Especial == "PosturaEvasiva", "Postura Evasiva lleva el agotamiento")
	exigir(A.Balance.PosturaEvasiva.Agotamiento == 6, "agotamiento de 6 s")
	local Z = A.Balance.Zonas
	exigir(Z.PozoRadio == 8 and Z.PozoDuracion == 8 and Z.PozoDefensa == -30, "Pozo: 8 studs, 8 s, -30 % defensa")
	exigir(Z.PozoIntervalo > 0.05 and Z.PozoIntervalo <= 1, "Pozo: intervalo razonable")
	local t = buscar("TormentaCuchillasVenenosas")
	local tv = efecto(t, "DanioTiempo")
	exigir(t.Cono ~= nil and t.Radio == 15 and tv.Veneno ~= nil, "Tormenta: cono de 15 studs con veneno")
	local cv = efecto(buscar("CorteVenenoso"), "DanioTiempo")
	exigir(cv.MaxStacks == 3, "Corte Venenoso: hasta 3 dosis")
end)

prueba("asesino: hito 4 habilitado, con categorías, calidades y recargas del documento", function()
	local esperado = {
		DesbloqueoMaestro = { "Rara", 2, 120, "Desbloqueo" },
		DesarmeTactico = { "Rara", 2, 120, "Desarme" },
		CriptoAnalisis = { "Epica", 3, 600, "Cripto" },
	}
	for id, e in esperado do
		local h = buscar(id)
		exigir(A.Pendientes[id] == nil, `{id} es del hito 4 y sigue pendiente`)
		exigir(
			h.Calidad == e[1] and h.Categoria == e[2] and h.Cooldown == e[3],
			`{id}: calidad, categoría o recarga cambiadas`
		)
		exigir(h.Especial == e[4], `{id}: especial {e[4]}`)
		exigir(h.RompeSigilo == false, `{id}: no rompe el sigilo`)
	end
	exigir(buscar("DesbloqueoMaestro").CobroDiferido == true, "UNLOCK cobra al confirmar")
	exigir(not buscar("CriptoAnalisis").CobroDiferido, "Cripto cobra al lanzar")
	exigir(not buscar("DesarmeTactico").CobroDiferido, "UNTRAP cobra al lanzar")
end)

prueba("regresión: la Bomba de Humo del Chatarrero no cambió", function()
	local Ch = cargar("ReplicatedStorage/Configs/ChatarreroConfig")
	local humo
	for _, h in Ch.Habilidades do
		if h.Id == "BombaHumo" then
			humo = h
		end
	end
	exigir(humo ~= nil, "existe")
	exigir(humo.Cooldown == 120 and humo.Radio == 12 and humo.Especial == "Humo", "recarga, radio y especial")
	exigir(
		#humo.Efectos == 1 and humo.Efectos[1].Tipo == "Invisible" and humo.Efectos[1].Duracion == 6,
		"sigilo de 6 s"
	)
	exigir(
		humo.Efectos[1].Modo == nil and humo.Efectos[1].Indetectable == nil,
		"invisibilidad genérica, sin opciones de Vanish"
	)
	exigir(Ch.Humo.Ceguera == 2, "su ceguera (un aturdimiento) sigue en 2 s")
	exigir(Ch.Trampa.Radio == 4 and Ch.Trampa.Duracion == 60, "la Trampa de Oso conserva radio y duración")
end)

prueba("asesino: hito 5 habilitado; las 30 implementadas en el servidor", function()
	exigir(next(A.Pendientes) == nil, "no queda ninguna pendiente")
	for _, h in A.Habilidades do
		exigir(h.Deshabilitada == nil, `{h.Id} sigue deshabilitada`)
	end
	local esperado = {
		AsesinatoCadena = { "Epica", 3, 600, "Cadena" },
		SifonVidaOscuro = { "Epica", 3, 600, "Sifon" },
		SombraPersistente = { "Epica", 3, 600, "SombraPersistente" },
		DanzaSombrasSuprema = { "Legendaria", 4, 1200, "Danza" },
		AsesinatoEclipse = { "Legendaria", 4, 1200, "Eclipse" },
		CampoEjecucionOculto = { "Legendaria", 4, 1200, "Campo" },
		FestinMilVenenos = { "Legendaria", 4, 1200, "Festin" },
		LegadoAsesino = { "Legendaria", 4, 1200, "Legado" },
	}
	for id, e in esperado do
		local h = buscar(id)
		exigir(h.Calidad == e[1] and h.Categoria == e[2] and h.Cooldown == e[3], `{id}: calidad, categoría o recarga`)
		exigir(h.Especial == e[4], `{id}: especial {e[4]}`)
	end
	local d = buscar("DominioSilencioAbsoluto")
	exigir(
		d.Calidad == "Legendaria" and d.Categoria == 4 and d.Cooldown == 1200,
		"Dominio: calidad, categoría, recarga"
	)
end)

prueba(
	"asesino: las recargas de 600 y 1200 s son largas (sobreviven muerte, reconexión y cambio de servidor)",
	function()
		for _, h in A.Habilidades do
			if h.Categoria >= 3 then
				exigir(h.Cooldown >= ClassConfig.CooldownLargo, `{h.Id}: {h.Cooldown} s no se guardaría en el perfil`)
			end
		end
	end
)

prueba("asesino: el Sifón se alimenta solo de ataques básicos explícitos", function()
	local basicos = {}
	for _, h in A.Habilidades do
		if h.AtaqueBasico then
			table.insert(basicos, h.Id)
		end
	end
	exigir(#basicos == 1 and basicos[1] == "EstocadaRapida", `ataques básicos: {table.concat(basicos, ",")}`)
	exigir(A.Balance.Sifon.Duracion == 6 and A.Balance.Sifon.Fraccion == 0.5, "6 s y 50 %")
end)

prueba("asesino: Danza acelera ataques sin tocar el daño, con piso", function()
	local D = A.Balance.Danza
	exigir(D.Duracion == 25 and D.FactorAtaque == 0.5, "25 s, x2")
	exigir(ClassConfig.GCDMinimo > 0 and ClassConfig.GCDMinimo < ClassConfig.GCD, "piso de ataques por segundo")
	exigir(next(buscar("DanzaSombrasSuprema").Efectos) == nil, "no agrega multiplicadores de daño")
end)

prueba("asesino: Eclipse por categoría, nunca una ejecución de jefes", function()
	local f = A.Balance.Eclipse.Fracciones
	exigir(f.RaidBoss <= f.Jefe and f.Jefe <= f.Elite and f.Elite <= f.Comun, "lo más protegido recibe menos")
	exigir(f.Comun <= 0.25 and f.Jugador <= 0.2 and f.RaidBoss <= 0.05, "topes del documento")
	exigir(buscar("AsesinatoEclipse").RequiereArma ~= nil, "con daga")
end)

prueba("asesino: Dominio del Silencio, configurable, con reglas de jefe y PvP, sin cruzar instancias", function()
	local d = buscar("DominioSilencioAbsoluto")
	local s = efecto(d, "Silenciar")
	exigir(s.Duracion == A.Balance.Silencio.Duracion and s.Duracion == 12, "12 s")
	exigir(s.ReduccionJefes == true and s.Rendimientos == true, "jefes a la mitad y rendimientos en PvP")
	exigir(
		d.Radio == A.Balance.Silencio.Radio and d.MismaInstancia == true,
		"área configurable y dentro de la instancia"
	)
end)

prueba("asesino: señuelo, Festín y Legado con sus límites", function()
	local S = A.Balance.SombraPersistente
	exigir(S.Duracion == 5 and S.Maximo == 1, "5 s, uno a la vez")
	exigir(A.Balance.Festin.Politica == "Propios", "por defecto solo detona los venenos propios")
	local L = A.Balance.Legado
	exigir(L.VidaRecuperada == 0.5 and L.Proteccion > 0 and L.Invisibilidad > 0, "Legado")
	local Z = A.Balance.Zonas
	exigir(
		Z.CampoDuracion == 10 and Z.CampoIntervalo > 0 and Z.CampoCeguera > Z.CampoIntervalo,
		"Campo: 10 s; la ceguera dura más que un pulso"
	)
end)

prueba("regresión: el silencio del Chatarrero no tomó las reglas del Dominio", function()
	local Ch = cargar("ReplicatedStorage/Configs/ChatarreroConfig")
	local hallado = false
	for _, h in Ch.Habilidades do
		for _, e in h.Efectos do
			if e.Tipo == "Silenciar" then
				hallado = true
				exigir(e.ReduccionJefes == nil and e.Rendimientos == nil, `{h.Id}: el silencio cambió de reglas`)
			end
		end
	end
	exigir(hallado, "el Chatarrero tiene un silencio")
end)
