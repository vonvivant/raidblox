--!nocheck
-- El catálogo del Summoner contra el documento maestro
-- (RAIDBLOX_SUMMONER_PROMPT_MAESTRO_INTEGRADO.md) y docs/summoner.md.
--
-- SkillIds, categorías y recargas copiados a mano del documento: si alguien
-- cambia la config sin cambiar el documento, esto falla.

local S = cargar("ReplicatedStorage/Configs/SummonerConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local T = cargar("ReplicatedStorage/Configs/TalentosConfig")

-- { Numero, SkillId, Id, Categoria, Recarga, Arquetipo|nil } en orden fijo.
local DOCUMENTO = {
	{ 1, "SUMMONER_001", "InvocarFisica", 1, 3 },
	{ 2, "SUMMONER_002", "InvocarMagica", 1, 3 },
	{ 3, "SUMMONER_003", "InvocarBuffer", 1, 3 },
	{ 4, "SUMMONER_004", "InvocarDebuffer", 1, 3 },
	{ 5, "SUMMONER_005", "TransferenciaVital", 2, 120 },
	{ 6, "SUMMONER_006", "SobrecargaNexo", 4, 1200 },
	{ 7, "SUMMON_PHYSICAL_001", "ZarpazoBrutal", 1, 2.5, "PHYSICAL" },
	{ 8, "SUMMON_PHYSICAL_002", "DesgarroProfundo", 1, 3, "PHYSICAL" },
	{ 9, "SUMMON_PHYSICAL_003", "EmbestidaSismica", 2, 120, "PHYSICAL" },
	{ 10, "SUMMON_PHYSICAL_004", "RugidoIntimidante", 2, 120, "PHYSICAL" },
	{ 11, "SUMMON_PHYSICAL_005", "FrenesiBestia", 3, 600, "PHYSICAL" },
	{ 12, "SUMMON_PHYSICAL_006", "CataclismoTelurico", 4, 1200, "PHYSICAL" },
	{ 13, "SUMMON_MAGICAL_001", "DescargaEterea", 1, 2.5, "MAGICAL" },
	{ 14, "SUMMON_MAGICAL_002", "ChispaCadena", 1, 3, "MAGICAL" },
	{ 15, "SUMMON_MAGICAL_003", "NovaElemental", 2, 120, "MAGICAL" },
	{ 16, "SUMMON_MAGICAL_004", "LluviaArcana", 2, 120, "MAGICAL" },
	{ 17, "SUMMON_MAGICAL_005", "SobrecargaMana", 3, 600, "MAGICAL" },
	{ 18, "SUMMON_MAGICAL_006", "SingularidadAstral", 4, 1200, "MAGICAL" },
	{ 19, "SUMMON_BUFFER_001", "PulsoVigor", 1, 2.5, "BUFFER" },
	{ 20, "SUMMON_BUFFER_002", "AuraEgida", 1, 3, "BUFFER" },
	{ 21, "SUMMON_BUFFER_003", "OndaRevitalizante", 2, 120, "BUFFER" },
	{ 22, "SUMMON_BUFFER_004", "VeloProtector", 2, 120, "BUFFER" },
	{ 23, "SUMMON_BUFFER_005", "CanticoCeleridad", 3, 600, "BUFFER" },
	{ 24, "SUMMON_BUFFER_006", "BendicionNexo", 4, 1200, "BUFFER" },
	{ 25, "SUMMON_DEBUFFER_001", "ToqueFragilidad", 1, 2.5, "DEBUFFER" },
	{ 26, "SUMMON_DEBUFFER_002", "MiasmaRalentizador", 1, 3, "DEBUFFER" },
	{ 27, "SUMMON_DEBUFFER_003", "GritoSilenciador", 2, 120, "DEBUFFER" },
	{ 28, "SUMMON_DEBUFFER_004", "VinculoTorpeza", 2, 120, "DEBUFFER" },
	{ 29, "SUMMON_DEBUFFER_005", "PlagaCorrupcion", 3, 600, "DEBUFFER" },
	{ 30, "SUMMON_DEBUFFER_006", "DominioAbismo", 4, 1200, "DEBUFFER" },
}

local function buscar(id: string)
	for _, h in S.Habilidades do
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

prueba("summoner: exactamente 30, en el orden y con los SkillIds del documento", function()
	exigir(#S.Habilidades == 30, `hay {#S.Habilidades} habilidades, tienen que ser 30`)
	for i, fila in DOCUMENTO do
		local h = S.Habilidades[i]
		exigir(h ~= nil, `falta la habilidad {i}`)
		exigir(h.Numero == fila[1], `posición {i}: Numero {h.Numero}`)
		exigir(h.Ref == fila[2], `posición {i}: Ref {h.Ref}, tendría que ser {fila[2]}`)
		exigir(h.Id == fila[3], `posición {i}: {h.Id}, tendría que ser {fila[3]}`)
		exigir(h.Categoria == fila[4], `{h.Id}: categoría {h.Categoria}, el documento dice {fila[4]}`)
		exigir(h.Cooldown == fila[5], `{h.Id}: recarga {h.Cooldown}, el documento dice {fila[5]}`)
		exigir(h.Arquetipo == fila[6], `{h.Id}: arquetipo {h.Arquetipo}, tendría que ser {fila[6]}`)
	end
end)

prueba("summoner: ids, números y referencias únicos", function()
	local vistos = {}
	for _, h in S.Habilidades do
		for _, clave in { h.Id, h.Ref, tostring(h.Numero) } do
			exigir(not vistos[clave], `repetido: {clave}`)
			vistos[clave] = true
		end
	end
end)

prueba("summoner: cada arquetipo trae dos Cat I, dos Cat II, una Cat III y una Cat IV", function()
	for _, arq in S.OrdenArquetipos do
		local def = S.Arquetipos[arq]
		exigir(def ~= nil and def.Id == arq, `falta el arquetipo {arq}`)
		exigir(#def.Habilidades == 6, `{arq} lista {#def.Habilidades} habilidades`)
		local porCat = { 0, 0, 0, 0 }
		for _, id in def.Habilidades do
			local h = buscar(id)
			exigir(h ~= nil, `{arq} lista {id}, que no existe`)
			exigir(h.Arquetipo == arq and h.Dueno == "Invocacion", `{id} no es de la entidad {arq}`)
			porCat[h.Categoria] += 1
		end
		exigir(
			porCat[1] == 2 and porCat[2] == 2 and porCat[3] == 1 and porCat[4] == 1,
			`{arq}: {porCat[1]}/{porCat[2]}/{porCat[3]}/{porCat[4]}, tendría que ser 2/2/1/1`
		)
	end
	local n = 0
	for _ in S.Arquetipos do
		n += 1
	end
	exigir(n == 4 and #S.OrdenArquetipos == 4, "tienen que ser exactamente cuatro arquetipos")
end)

prueba("summoner: las personales no hacen daño (el jugador no ataca en persona)", function()
	for i = 1, 6 do
		local h = S.Habilidades[i]
		exigir(h.Dueno == nil, `{h.Id} es personal y dice que la lanza la entidad`)
		exigir(h.Objetivo == "Propio", `{h.Id} apunta a {h.Objetivo}`)
		exigir(#h.Efectos == 0, `{h.Id} tiene efectos directos`)
		exigir(h.Especial ~= nil, `{h.Id} no tiene mecánica`)
	end
	for i = 1, 4 do
		local h = S.Habilidades[i]
		exigir(
			h.Selector == true and h.Invoca == S.OrdenArquetipos[i],
			`{h.Id} no invoca {S.OrdenArquetipos[i]} desde el selector`
		)
	end
	exigir(ClassConfig.Clases.Summoner.SinAtaquePersonal == true, "la clase tiene que marcar que no ataca en persona")
end)

prueba("summoner: recargas exactas en Cat II-IV y valores fijos del documento", function()
	for _, h in S.Habilidades do
		exigir((h.RecargaExacta == true) == (h.Categoria >= 2), `{h.Id}: RecargaExacta no coincide con su categoría`)
	end
	local b = S.Balance
	exigir(b.SobrecargaNexo.Duracion == 20, "Sobrecarga del Nexo dura 20 s")
	exigir(b.SobrecargaNexo.FactorRecarga == 0.5, "Sobrecarga del Nexo: ×0,5 en recargas")
	exigir(b.SobrecargaNexo.EscalaVisual == 2, "Sobrecarga del Nexo: escala visual ×2")
	exigir(b.Transferencia.FraccionVidaActual == 0.25, "Transferencia: 25 % de la vida actual")
	exigir(b.Invocacion.RecargaReemplazo >= 3, "el reemplazo no puede ser más rápido que la recarga de invocar")
	exigir(efecto(buscar("PulsoVigor"), "Aura").Porcentaje == 15, "Pulso de Vigor: +15 %")
	exigir(efecto(buscar("AuraEgida"), "Aura").Porcentaje == 20, "Aura de Égida: +20 %")
	exigir(efecto(buscar("ToqueFragilidad"), "Aura").Porcentaje == -20, "Toque de Fragilidad: −20 %")
	exigir(efecto(buscar("ToqueFragilidad"), "Aura").Duracion == 8, "Toque de Fragilidad: 8 s")
	exigir(efecto(buscar("MiasmaRalentizador"), "Ralentizar").Porcentaje == 30, "Miasma: −30 %")
	exigir(efecto(buscar("MiasmaRalentizador"), "Ralentizar").Duracion == 5, "Miasma: 5 s")
	exigir(efecto(buscar("GritoSilenciador"), "Silenciar").Duracion == 4, "Grito: 4 s")
	exigir(buscar("GritoSilenciador").Radio == 15, "Grito: 15 studs")
	exigir(efecto(buscar("VinculoTorpeza"), "Inmovilizar").Duracion == 3.5, "Vínculo: 3,5 s")
	exigir(efecto(buscar("EmbestidaSismica"), "Aturdir").Duracion == 1.5, "Embestida: 1,5 s")
	exigir(buscar("LluviaArcana").Zona.Duracion == 5, "Lluvia Arcana: 5 s")
	exigir(buscar("DominioAbismo").Radio == 30, "Dominio: 30 studs")
	exigir(efecto(buscar("DesgarroProfundo"), "DanioTiempo").MaxStacks == b.Topes.DosisSangrado, "sangrado con tope")
end)

prueba("summoner: toda pendiente está deshabilitada con su motivo, y ninguna otra", function()
	for _, h in S.Habilidades do
		local hito = S.Pendientes[h.Id]
		if hito then
			exigir(
				type(h.Deshabilitada) == "string" and string.find(h.Deshabilitada, hito, 1, true) ~= nil,
				`{h.Id} pendiente sin motivo`
			)
		else
			exigir(h.Deshabilitada == nil, `{h.Id} está deshabilitada sin estar pendiente`)
		end
	end
	for id in S.Pendientes do
		exigir(buscar(id) ~= nil, `PENDIENTES nombra {id}, que no existe`)
	end
end)

prueba("summoner: la clase está registrada con barras derivadas", function()
	local def = ClassConfig.Clases.Summoner
	exigir(def ~= nil, "falta la clase Summoner")
	exigir(table.find(ClassConfig.Orden, "Summoner") ~= nil, "Summoner no está en el orden")
	exigir(def.Habilidades == S.Habilidades, "la clase no usa las 30 de SummonerConfig")
	exigir(def.Barras == 4 and #def.Categorias == 4, "cuatro barras, cuatro categorías")
	exigir(def.BarrasDerivadas == true, "las barras del Summoner son derivadas")
	exigir(#ClassConfig.BarrasPorDefecto("Summoner") == 0, "sin barras por defecto")
	-- Ni una lista guardada (con ids válidos) cuenta: las arma la entidad.
	local guardadas = { Summoner = { "ZarpazoBrutal", "TransferenciaVital" } }
	exigir(#ClassConfig.BarrasDe("Summoner", guardadas, nil) == 0, "una lista guardada no puede contar")
	-- Las demás clases siguen igual.
	exigir(#ClassConfig.BarrasPorDefecto("Arquero") > 0, "el Arquero perdió sus barras por defecto")
end)

prueba("summoner: perfiles de las entidades completos y positivos", function()
	for _, arq in S.OrdenArquetipos do
		local p = S.Arquetipos[arq].Perfil
		for _, campo in
			{ "Vida", "Mana", "RegenMana", "Ataque", "Poder", "Defensa", "VelocidadMovimiento", "MultiplicadorAmenaza" }
		do
			exigir(type(p[campo]) == "number" and p[campo] > 0, `{arq}.{campo} = {p[campo]}`)
		end
		exigir(p.Critico >= 0 and p.Critico < 1, `{arq}: crítico fuera de rango`)
	end
	exigir(
		S.Arquetipos.PHYSICAL.Perfil.MultiplicadorAmenaza > S.Arquetipos.MAGICAL.Perfil.MultiplicadorAmenaza,
		"la física es la que protege"
	)
	exigir(S.Arquetipos.BUFFER.IA.Atiende == "Aliados", "la buffer atiende aliados")
	local ia = S.Balance.IA
	exigir(
		ia.DistanciaSeguir < ia.DistanciaEnganche and ia.DistanciaEnganche < ia.DistanciaCorrea,
		"distancias de IA ordenadas"
	)
end)

prueba("summoner: las skins son solo estéticas y no hay arte inventado", function()
	local PERMITIDOS = {
		Id = true,
		Arquetipo = true,
		Nombre = true,
		Descripcion = true,
		Plantilla = true,
		PorDefecto = true,
		Habilitada = true,
		ArtePendiente = true,
		Desbloqueo = true,
	}
	local defectos = {}
	local ids = {}
	for _, s in S.Skins do
		for campo in s do
			exigir(PERMITIDOS[campo], `la skin {s.Id} tiene el campo {campo}: una skin no toca el combate`)
		end
		exigir(not ids[s.Id], `skin repetida: {s.Id}`)
		ids[s.Id] = true
		exigir(S.Arquetipos[s.Arquetipo] ~= nil, `{s.Id}: arquetipo {s.Arquetipo}`)
		if s.PorDefecto then
			exigir(not defectos[s.Arquetipo], `{s.Arquetipo} tiene dos skins por defecto`)
			defectos[s.Arquetipo] = s.Id
			exigir(s.Habilitada, `{s.Id} por defecto y deshabilitada`)
		else
			exigir(s.ArtePendiente and not s.Habilitada, `{s.Id} habilitada sin arte`)
		end
		exigir(s.Plantilla == nil, `{s.Id} nombra una plantilla que no existe en el repo`)
	end
	for _, arq in S.OrdenArquetipos do
		exigir(defectos[arq] == S.Arquetipos[arq].SkinPorDefecto, `{arq}: la skin por defecto no coincide`)
	end
end)

prueba("summoner: talentos válidos y ninguno de recarga toca Cat II-IV ni las invocaciones", function()
	local arbol = T.Arbol.Summoner
	exigir(arbol ~= nil and #arbol == 9, "el Summoner necesita sus 9 talentos")
	for _, t in arbol do
		if t.Habilidad ~= "*" then
			local h = buscar(t.Habilidad)
			exigir(h ~= nil, `{t.Id} apunta a {t.Habilidad}, que no existe`)
			if t.Por.Recarga then
				exigir(h.Categoria == 1 and not h.Invoca, `{t.Id} acorta la recarga de {h.Id}`)
			end
		elseif t.Por.Recarga then
			exigir(false, `{t.Id} acorta todas las recargas`)
		end
	end
end)

prueba("summoner: estadísticas de las entidades por nivel", function()
	for _, arq in S.OrdenArquetipos do
		local s1 = S.StatsDe(arq, 1)
		local s50 = S.StatsDe(arq, 50)
		local p = S.Arquetipos[arq].Perfil
		exigir(s1.VidaMax == p.Vida and s1.Ataque == p.Ataque, `{arq}: nivel 1 = perfil base`)
		exigir(s50.VidaMax > s1.VidaMax and s50.Defensa > s1.Defensa, `{arq}: crece con el nivel`)
		exigir(s1.MultiplicadorAmenaza == p.MultiplicadorAmenaza, `{arq}: amenaza del perfil`)
		exigir(s1.RoboVida == 0 and s1.Esquiva == 0, `{arq}: sin robo de vida ni esquiva`)
		local raro = S.StatsDe(arq, -5)
		exigir(raro.VidaMax == s1.VidaMax, `{arq}: un nivel inválido cuenta como 1`)
	end
	exigir(S.ArquetipoDeInvocacion("InvocarBuffer") == "BUFFER", "InvocarBuffer invoca BUFFER")
	exigir(S.ArquetipoDeInvocacion("ZarpazoBrutal") == nil, "una habilidad de entidad no invoca")
end)

prueba("summoner: números del hito E", function()
	local b = S.Balance
	exigir(b.Frenesi.Factor == 2 and b.Frenesi.Duracion == 10, "Frenesí: el doble, 10 s")
	exigir(b.Sobrecarga.Duracion == 10, "Sobrecarga de Maná: 10 s")
	exigir(b.Sobrecarga.MaxObjetivos >= 1 and b.Sobrecarga.Fraccion < 1, "la explosión tiene tope y pega menos")
	exigir(b.Cadena.Saltos == 2, "Chispa: tres enemigos en total")
	exigir(b.Singularidad.Atraccion > 0 and b.Singularidad.Atraccion < 1, "la atracción no cruza el centro")
	local lluvia
	for _, h in S.Habilidades do
		if h.Id == "LluviaArcana" then
			lluvia = h
		end
	end
	exigir(lluvia.Zona.MaxObjetivos ~= nil and lluvia.Zona.MaxImpactos == 5, "Lluvia con presupuesto por pulso")
	for _, id in
		{
			"ZarpazoBrutal",
			"DesgarroProfundo",
			"EmbestidaSismica",
			"RugidoIntimidante",
			"FrenesiBestia",
			"CataclismoTelurico",
			"DescargaEterea",
			"ChispaCadena",
			"NovaElemental",
			"LluviaArcana",
			"SobrecargaMana",
			"SingularidadAstral",
		}
	do
		exigir(S.Pendientes[id] == nil, `{id} sigue pendiente`)
	end
end)

prueba("summoner: números del hito F y ya no quedan pendientes de entidad", function()
	local b = S.Balance
	exigir(b.Cantico.Porcentaje == 35 and b.Cantico.Duracion == 12, "Cántico: +35 %, 12 s")
	exigir(b.Bendicion.Duracion == 15, "Bendición: 15 s")
	exigir(b.Onda.FraccionVida == 0.2, "Onda: 20 % de la vida máxima")
	exigir(b.Miasma.Porcentaje == 30 and b.Miasma.Duracion == 5, "Miasma: −30 %, 5 s")
	exigir(b.Dominio.Porcentaje == 70 and b.Dominio.Duracion == 10, "Dominio: −70 %, 10 s")
	exigir(b.Dominio.FactorJefes < 1, "Dominio: menos contra jefes")
	exigir(ClassConfig.ReduccionDefensaMaxima == b.Topes.ReduccionDefensa, "el tope de defensa es uno solo")
	exigir(b.Dominio.Porcentaje <= ClassConfig.ReduccionDefensaMaxima, "el Dominio solo no pasa el tope")
	for _, h in S.Habilidades do
		if h.Dueno == "Invocacion" then
			exigir(S.Pendientes[h.Id] == nil, `{h.Id} sigue pendiente`)
		end
	end
end)

prueba("summoner: barras derivadas como pide el maestro", function()
	local function porBarra(lista)
		local cuenta = { 0, 0, 0, 0 }
		for _, id in lista do
			local h = nil
			for _, x in S.Habilidades do
				if x.Id == id then
					h = x
				end
			end
			exigir(h ~= nil, `{id} no existe`)
			exigir(not h.Selector, `{id} es del selector y quedó en una barra`)
			cuenta[h.Categoria] += 1
		end
		return cuenta
	end
	for _, arq in S.OrdenArquetipos do
		local lista = S.BarrasDerivadas(arq)
		local c = porBarra(lista)
		exigir(
			c[1] == 2 and c[2] == 3 and c[3] == 1 and c[4] == 2,
			`{arq}: {c[1]}/{c[2]}/{c[3]}/{c[4]}, tendría que ser 2/3/1/2`
		)
		exigir(
			table.find(lista, "TransferenciaVital") and table.find(lista, "SobrecargaNexo"),
			`{arq}: faltan las personales`
		)
		for _, id in lista do
			local h
			for _, x in S.Habilidades do
				if x.Id == id then
					h = x
				end
			end
			exigir(h.Dueno == nil or h.Arquetipo == arq, `{arq}: {id} es de otra entidad`)
		end
		for _, n in c do
			exigir(n <= 4, `{arq}: una barra con más de 4`)
		end
	end
	local sola = S.BarrasDerivadas(nil)
	exigir(
		#sola == 2 and sola[1] == "TransferenciaVital" and sola[2] == "SobrecargaNexo",
		"sin entidad, solo las personales"
	)
	exigir(#S.BarrasDerivadas("NOEXISTE") == 2, "un arquetipo inventado no arma barras")
end)

prueba("summoner: skins (política B) con lo guardado validado", function()
	for _, arq in S.OrdenArquetipos do
		local def = S.Arquetipos[arq]
		exigir(S.SkinValida(arq, def.SkinPorDefecto), `{arq}: la de por defecto es válida`)
		exigir(S.SkinDe(nil, arq) == def.SkinPorDefecto, `{arq}: sin nada guardado, la de por defecto`)
		exigir(S.SkinDe({ [arq] = "NoExiste" }, arq) == def.SkinPorDefecto, `{arq}: basura guardada vuelve al default`)
		exigir(
			S.SkinDe({ [arq] = 5 :: any }, arq) == def.SkinPorDefecto,
			`{arq}: un número guardado vuelve al default`
		)
		-- Hoy hay una sola habilitada por arquetipo: no hay "siguiente".
		exigir(S.SiguienteSkin(arq, def.SkinPorDefecto) == nil, `{arq}: no hay otra skin habilitada todavía`)
	end
	exigir(not S.SkinValida("PHYSICAL", "MagicaBase"), "una skin de otro arquetipo no vale")
	exigir(not S.SkinValida("PHYSICAL", "StoneGolem"), "una skin con arte pendiente no vale")
	exigir(S.SkinDe({ PHYSICAL = "StoneGolem" }, "PHYSICAL") == "FisicaBase", "arte pendiente: vuelve al default")
	exigir(S.SkinDe({}, "NOEXISTE") == nil, "arquetipo inventado")
end)

prueba("summoner: skins del perfil — viejos, basura, falsificados y duplicados (K.4)", function()
	-- Perfil viejo (sin el campo) y tipos equivocados: todo por defecto.
	for _, valor in { nil, 5, "FisicaBase", true, { 1, 2, 3 } } do
		local efectivas = S.SkinsEfectivas(valor)
		for _, arq in S.OrdenArquetipos do
			exigir(efectivas[arq] == S.Arquetipos[arq].SkinPorDefecto, `{arq} con {tostring(valor)}: default`)
		end
	end
	-- Basura mezclada con algo válido: queda solo lo válido.
	local mezcla = { PHYSICAL = "FisicaBase", MAGICAL = "StoneGolem", BUFFER = 7, [3] = "x", NOEXISTE = "FisicaBase" }
	local limpio = S.SkinsGuardadas(mezcla)
	exigir(limpio.PHYSICAL == "FisicaBase", "lo válido queda")
	exigir(
		limpio.MAGICAL == nil and limpio.BUFFER == nil and limpio.NOEXISTE == nil and limpio[3] == nil,
		"la basura no"
	)
	-- Falsificados: arquetipo inventado, skin de otro arquetipo, arte pendiente, tipos.
	local _, m1 = S.ResolverEleccion(nil, "DRAGON", "FisicaBase")
	exigir(m1 == "ARQUETIPO", "arquetipo inventado")
	local _, m2 = S.ResolverEleccion(nil, "PHYSICAL", "MagicaBase")
	exigir(m2 == "SKIN", "skin de otro arquetipo")
	local _, m3 = S.ResolverEleccion(nil, "PHYSICAL", "StoneGolem")
	exigir(m3 == "SKIN", "skin sin arte")
	local _, m4 = S.ResolverEleccion(nil, "PHYSICAL", { Id = "FisicaBase" })
	exigir(m4 == "SKIN", "una tabla no es una skin")
	local _, m5 = S.ResolverEleccion(nil, 1, "FisicaBase")
	exigir(m5 == "ARQUETIPO", "un número no es un arquetipo")
	-- Válido y duplicado: idempotente, y no se lleva puesto lo demás.
	local una = S.ResolverEleccion({ MAGICAL = "MagicaBase" }, "PHYSICAL", "FisicaBase")
	local dos = S.ResolverEleccion(una, "PHYSICAL", "FisicaBase")
	exigir(una.PHYSICAL == "FisicaBase" and una.MAGICAL == "MagicaBase", "agrega sin borrar")
	exigir(dos.PHYSICAL == una.PHYSICAL and dos.MAGICAL == una.MAGICAL, "pedirla dos veces da lo mismo")
	-- Lo guardado siempre viaja limpio.
	local sucia = S.ResolverEleccion({ PHYSICAL = "StoneGolem", BUFFER = 9 }, "MAGICAL", "MagicaBase")
	exigir(sucia.PHYSICAL == nil and sucia.BUFFER == nil and sucia.MAGICAL == "MagicaBase", "limpia al guardar")
end)

prueba("summoner: una skin con requisito no es elegible aunque se habilite (K, hallazgo 6)", function()
	local copia
	for _, sk in S.Skins do
		if sk.Id == "StoneGolem" then
			copia = sk
		end
	end
	local antes = copia.Habilitada
	copia.Habilitada = true -- simula que llegó el arte
	local valida = S.SkinValida("PHYSICAL", "StoneGolem")
	copia.Habilitada = antes
	exigir(not valida, "con Desbloqueo pendiente, no se puede elegir gratis")
	exigir(S.SkinValida("PHYSICAL", "FisicaBase"), "la de por defecto sí")
end)
