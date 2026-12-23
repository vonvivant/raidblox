--!nocheck
-- El catálogo del Bardo y Bufón contra el documento maestro V2
-- (RAIDBLOX_BARDO_BUFON_PROMPT_MAESTRO_INTEGRADO_V2.md, tabla I.3A) y
-- docs/bardo-bufon.md.
--
-- SkillIds, pilares, categorías, recargas, orientación del efecto y ejes copiados a mano
-- del documento: si alguien cambia la config sin cambiar el documento, falla.

local B = cargar("ReplicatedStorage/Configs/BardoBufonConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local T = cargar("ReplicatedStorage/Configs/TalentosConfig")

-- { Numero, Id, Pilar, Categoria, Recarga, Calidad, Orientacion|nil }
local DOCUMENTO = {
	{ 1, "BaladaBastionArcano", "Canto", 1, 3, "Comun", "MAGICAL" },
	{ 2, "HimnoMuroBronce", "Canto", 1, 3, "Inusual", "PHYSICAL" },
	{ 3, "DanzaFilo", "Baile", 1, 3, "Comun", "PHYSICAL" },
	{ 4, "ZapateoChispas", "Baile", 1, 3, "Inusual", "MAGICAL" },
	{ 5, "BurlaDesconcertante", "Bufon", 1, 3, "Comun" },
	{ 6, "ZancadillaGrotesca", "Bufon", 1, 3, "Inusual" },
	{ 7, "AcordeAsalto", "Danio", 1, 2, "Comun" },
	{ 8, "MalabarismoOfensivo", "Danio", 1, 2.5, "Inusual" },
	{ 9, "AriaRefugioAstral", "Canto", 2, 120, "Rara", "MAGICAL" },
	{ 10, "SinfoniaGuardianHierro", "Canto", 2, 120, "Rara", "PHYSICAL" },
	{ 11, "DanzaBerserker", "Baile", 2, 120, "Rara", "PHYSICAL" },
	{ 12, "BalletConjuroAcelerado", "Baile", 2, 120, "Rara", "MAGICAL" },
	{ 13, "RisaSardonica", "Bufon", 2, 120, "Rara" },
	{ 14, "ImitacionBurlesca", "Bufon", 2, 120, "Rara" },
	{ 15, "OndasChoqueSonicas", "Danio", 2, 120, "Rara" },
	{ 16, "CorteArmonico", "Danio", 2, 120, "Rara" },
	{ 17, "CantoArchimagoProtector", "Canto", 3, 600, "Epica", "MAGICAL" },
	{ 18, "DanzaDiosGuerra", "Baile", 3, 600, "Epica", "PHYSICAL" },
	{ 19, "BromaMacabra", "Bufon", 3, 600, "Epica" },
	{ 20, "FintaHumillante", "Bufon", 3, 600, "Epica" },
	{ 21, "ConciertoRuina", "Danio", 3, 600, "Epica" },
	{ 22, "DanzaCuchillosAcordes", "Danio", 3, 600, "Epica" },
	{ 23, "OdaCorazonMontana", "Canto", 3, 600, "Epica", "PHYSICAL" },
	{ 24, "ZapateoArcanista", "Baile", 3, 600, "Epica", "MAGICAL" },
	{ 25, "SinfoniaCelestialGranJuglar", "Canto", 4, 1200, "Legendaria", "MAGICAL" },
	{ 26, "BalletEpicoHorda", "Baile", 4, 1200, "Legendaria", "PHYSICAL" },
	{ 27, "BanqueteBufon", "Bufon", 4, 1200, "Legendaria" },
	{ 28, "CaosAbsolutoJuglar", "Bufon", 4, 1200, "Legendaria" },
	{ 29, "GranFinale", "Danio", 4, 1200, "Legendaria" },
	{ 30, "DanzaMuerteAcordes", "Danio", 4, 1200, "Legendaria" },
}

-- La tabla I.3A: ejes de cada Canto/Baile (valores iniciales de balance).
local I3A = {
	BaladaBastionArcano = { DefensaMagica = 20 },
	HimnoMuroBronce = { DefensaFisica = 20 },
	DanzaFilo = { AtaqueFisico = 15 },
	ZapateoChispas = { AtaqueMagico = 15 },
	AriaRefugioAstral = { DefensaMagica = 30 },
	SinfoniaGuardianHierro = { DefensaFisica = 35, ResistenciaEmpuje = 20 },
	DanzaBerserker = { AtaqueFisico = 30, VelocidadAtaque = 20 },
	BalletConjuroAcelerado = { AtaqueMagico = 30, VelocidadCasteo = 20 },
	CantoArchimagoProtector = { RegenMana = 100, MitigacionMagica = 15 },
	DanzaDiosGuerra = { VelocidadAtaque = 100, CriticoFisico = 15 },
	OdaCorazonMontana = { EscudoFisico = 25, RegenVida = 1 },
	ZapateoArcanista = { CriticoMagico = 15, CostoMagico = 20, RecargaMagica = 10 },
	SinfoniaCelestialGranJuglar = { VidaMaxima = 20, EscudoMagico = 25 },
	BalletEpicoHorda = { DanioFisico = 50 },
}

-- Ejes que el rediseño prohíbe en cada pilar (Cantos no atacan, Bailes no
-- defienden) y efectos viejos que ya no valen (025/026/017 antiguos).
local OFENSIVOS = {
	AtaqueFisico = true,
	AtaqueMagico = true,
	DanioFisico = true,
	VelocidadAtaque = true,
	VelocidadCasteo = true,
	CriticoFisico = true,
	CriticoMagico = true,
	CostoMagico = true,
	RecargaMagica = true,
}
local DEFENSIVOS = {
	DefensaMagica = true,
	DefensaFisica = true,
	ResistenciaEmpuje = true,
	MitigacionMagica = true,
	EscudoFisico = true,
	EscudoMagico = true,
	VidaMaxima = true,
	RegenVida = true,
	RegenMana = true,
}

prueba("bardo: 30 habilidades en el orden fijo BARDO_001…030", function()
	exigir(#B.Habilidades == 30, `hay {#B.Habilidades}`)
	for i, fila in DOCUMENTO do
		local h = B.Habilidades[i]
		exigir(h.Numero == fila[1], `posición {i}: número {h.Numero}`)
		exigir(h.Ref == string.format("BARDO_%03d", fila[1]), `posición {i}: ref {h.Ref}`)
		exigir(h.Id == fila[2], `posición {i}: id {h.Id}, el documento dice {fila[2]}`)
		exigir(h.Categoria == fila[4], `{h.Id}: categoría {h.Categoria}`)
		exigir(h.Cooldown == fila[5], `{h.Id}: recarga {h.Cooldown}, el documento dice {fila[5]}`)
		exigir(h.Calidad == fila[6], `{h.Id}: calidad {h.Calidad}`)
		local f = B.Fichas[h.Id]
		exigir(f ~= nil, `{h.Id}: sin ficha`)
		exigir(f.Pilar == fila[3], `{h.Id}: pilar {f.Pilar}`)
		exigir(f.Orientacion == fila[7], `{h.Id}: orientación de efecto {tostring(f.Orientacion)}`)
	end
end)

prueba("bardo: pilares 7–7–8–8 y categorías 8–8–8–6", function()
	local pilares, cats = {}, {}
	for _, h in B.Habilidades do
		local p = B.Fichas[h.Id].Pilar
		pilares[p] = (pilares[p] or 0) + 1
		cats[h.Categoria] = (cats[h.Categoria] or 0) + 1
	end
	exigir(pilares.Canto == 7 and pilares.Baile == 7, "Cantos y Bailes: 7 y 7")
	exigir(pilares.Bufon == 8 and pilares.Danio == 8, "Bufón y Daño: 8 y 8")
	exigir(cats[1] == 8 and cats[2] == 8 and cats[3] == 8 and cats[4] == 6, "categorías 8–8–8–6")
end)

prueba("bardo: Cantos 4 mágicos + 3 físicos, Bailes 3 mágicos + 4 físicos (I.3A)", function()
	local n = { Canto = { MAGICAL = 0, PHYSICAL = 0 }, Baile = { MAGICAL = 0, PHYSICAL = 0 } }
	for _, h in B.Habilidades do
		local f = B.Fichas[h.Id]
		if f.Pilar == "Canto" or f.Pilar == "Baile" then
			n[f.Pilar][f.Orientacion] += 1
		end
	end
	exigir(n.Canto.MAGICAL == 4 and n.Canto.PHYSICAL == 3, "Cantos 4M/3F")
	exigir(n.Baile.MAGICAL == 3 and n.Baile.PHYSICAL == 4, "Bailes 3M/4F")
end)

prueba("bardo: los ejes de los 14 son exactamente los de la tabla I.3A", function()
	local vistos = 0
	for id, ejes in I3A do
		local f = B.Fichas[id]
		exigir(f and f.Ejes, `{id}: sin ejes`)
		for eje, valor in ejes do
			exigir(f.Ejes[eje] == valor, `{id}.{eje} = {tostring(f.Ejes[eje])}, la I.3A dice {valor}`)
		end
		for eje in f.Ejes do
			exigir(ejes[eje] ~= nil, `{id} tiene {eje}, que no está en la I.3A`)
		end
		vistos += 1
	end
	exigir(vistos == 14, "14 buffs")
end)

prueba("bardo: Cantos solo defienden y Bailes solo atacan", function()
	for _, h in B.Habilidades do
		local f = B.Fichas[h.Id]
		if f.Pilar == "Canto" then
			for eje in f.Ejes do
				exigir(not OFENSIVOS[eje], `el Canto {h.Id} da {eje}, que es ofensivo`)
			end
		elseif f.Pilar == "Baile" then
			for eje in f.Ejes do
				exigir(not DEFENSIVOS[eje], `el Baile {h.Id} da {eje}, que es defensivo`)
			end
		end
	end
end)

prueba("bardo: 14 buffs de 120 s y la duración no es la recarga", function()
	exigir(B.Balance.DuracionBuff == 120, "DuracionBuff = 120")
	local n = 0
	for _, h in B.Habilidades do
		local f = B.Fichas[h.Id]
		if f.Pilar == "Canto" or f.Pilar == "Baile" then
			n += 1
			-- Cooldown ≠ Duracion: una Cat II recarga 120, pero eso es la recarga.
			local esperado = ({ 3, 120, 600, 1200 })[h.Categoria]
			exigir(h.Cooldown == esperado, `{h.Id}: recarga {h.Cooldown}`)
			exigir(h.Objetivo == "Propio" and h.Especial == "BardoBuff", `{h.Id}: lo resuelve el manager`)
			exigir(#h.Efectos == 0, `{h.Id}: no aplica efectos del motor al lanzar`)
		end
	end
	exigir(n == 14, "son 14")
end)

prueba("bardo: Cat II–IV con recarga exacta; Cat I de 2 a 3 s", function()
	for _, h in B.Habilidades do
		if h.Categoria >= 2 then
			exigir(h.RecargaExacta == true, `{h.Id} sin RecargaExacta`)
		else
			exigir(h.Cooldown >= 2 and h.Cooldown <= 3, `{h.Id}: recarga Cat I {h.Cooldown}`)
			exigir(not h.RecargaExacta, `{h.Id}: la Cat I no es exacta`)
		end
	end
end)

prueba("bardo: 028 es área de 25 studs y los otros siete debuffs individuales", function()
	for _, h in B.Habilidades do
		if B.Fichas[h.Id].Pilar == "Bufon" then
			if h.Id == "CaosAbsolutoJuglar" then
				exigir(h.Objetivo == "AreaEnemigos" and h.Radio == 25, "028 AoE 25")
			else
				exigir(h.Objetivo == "Enemigo", `{h.Id}: individual`)
			end
		end
	end
end)

prueba("bardo: duraciones de los debuffs del maestro", function()
	local D = {
		BurlaDesconcertante = 6,
		ZancadillaGrotesca = 4,
		RisaSardonica = 8,
		ImitacionBurlesca = 4,
		BromaMacabra = 10,
		BanqueteBufon = 6,
		CaosAbsolutoJuglar = 8,
	}
	for id, d in D do
		exigir(B.Fichas[id].Debuff.Duracion == d, `{id}: {B.Fichas[id].Debuff.Duracion} s`)
	end
	exigir(B.Fichas.BurlaDesconcertante.Debuff.Magnitud == 15, "−15 % precisión")
	exigir(B.Fichas.ZancadillaGrotesca.Debuff.Magnitud == 30, "−30 % movimiento")
	exigir(B.Fichas.RisaSardonica.Debuff.Magnitud == 20, "+20 % daño recibido")
	exigir(B.Fichas.BromaMacabra.Debuff.Magnitud == 50, "defensas al 50 %")
	exigir(B.Balance.Canal.Duracion == 6, "canal de 6 s")
	exigir(B.Fichas.GranFinale.Danio.Golpes == 4, "Finale x4")
	exigir(B.Habilidades[21].Radio == 12, "Concierto 12 studs")
end)

prueba("bardo: registrada como clase de 4 barras con su catálogo", function()
	local def = ClassConfig.Clases.BardoBufon
	exigir(def ~= nil, "no está en ClassConfig")
	exigir(def.Barras == 4 and def.Habilidades == B.Habilidades, "barras y catálogo")
	exigir(table.find(ClassConfig.Orden, "BardoBufon"), "falta en el selector")
	exigir(#ClassConfig.BarrasPorDefecto("BardoBufon") == 16, "16 por defecto")
end)

prueba("bardo: ids únicos entre TODAS las clases (las recargas largas son por id)", function()
	local dueno = {}
	for clase, def in ClassConfig.Clases do
		for _, h in def.Habilidades do
			if dueno[h.Id] and dueno[h.Id] ~= clase and (clase == "BardoBufon" or dueno[h.Id] == "BardoBufon") then
				error(`{h.Id} está en {clase} y en {dueno[h.Id]}`)
			end
			dueno[h.Id] = clase
		end
	end
end)

prueba("bardo: ninguna clase, raza ni arma condiciona cantos y bailes", function()
	-- La afinidad del receptor se eliminó por completo de la configuración.
	exigir(
		B.AfinidadClase == nil and B.AfinidadArma == nil and B.AfinidadDe == nil,
		"siguen publicándose filtros obsoletos de afinidad"
	)
	for _, h in B.Habilidades do
		local f = B.Fichas[h.Id]
		if f.Pilar == "Canto" or f.Pilar == "Baile" then
			exigir(f.Ejes ~= nil, `{h.Id}: faltan los efectos de la habilidad`)
			exigir(
				f.Orientacion == "MAGICAL" or f.Orientacion == "PHYSICAL",
				`{h.Id}: la orientación es solo descriptiva`
			)
			exigir(
				not string.find(string.lower(h.Descripcion), "afinidad", 1, true),
				`{h.Id}: la descripción aún exige afinidad`
			)
		end
	end
	-- Sigue existiendo el catálogo de TODAS las clases; ninguna se usa
	-- para decidir quién recibe un buff. Solo el servidor valida la Party.
	for clase in ClassConfig.Clases do
		exigir(type(clase) == "string", "identificador de clase inválido")
	end
end)

prueba("bardo: escuela del daño según el arma del servidor", function()
	exigir(B.EscuelaDe(nil) == "Fisico", "puños")
	exigir(B.EscuelaDe("Espada") == "Fisico" and B.EscuelaDe("Daga") == "Fisico", "filo")
	exigir(B.EscuelaDe("Baculo") == "Magico", "báculo")
	exigir(B.EscuelaDe("Arco") == nil and B.EscuelaDe("Ballesta") == nil, "arco no es instrumento")
	exigir(B.EscuelaDe("Espada", true) == nil, "rota")
	exigir(B.EscuelaDe("Inventada") == nil, "tipo inventado")
end)

prueba("bardo: los pilares siguen, pero ninguno exige postura (hito L)", function()
	local n = { Canto = 0, Baile = 0, Bufon = 0, Danio = 0 }
	for _, h in B.Habilidades do
		local f = B.Fichas[h.Id]
		n[f.Pilar] += 1
		exigir(h.Postura == nil and f.Postura == nil, `{h.Id}: sin postura`)
	end
	exigir(n.Canto == 7 and n.Baile == 7 and n.Bufon == 8 and n.Danio == 8, "pilares 7/7/8/8")
	exigir(B.PosturaDe == nil and B.PosturaInicial == nil, "sin PosturaDe ni postura inicial")
	exigir(B.Balance.EsperaPostura == nil, "sin espera de postura")
end)

prueba("bardo: topes finitos para todos los ejes de los buffs", function()
	for id, ejes in I3A do
		for eje, valor in ejes do
			local tope = B.Balance.Topes[eje]
			exigir(typeof(tope) == "number" and tope > 0 and tope < math.huge, `{eje} sin tope`)
			exigir(valor <= tope, `{id}.{eje} = {valor} supera el tope {tope}`)
		end
	end
	exigir(B.Balance.Topes.RecargaMagica <= 10, "recarga máx. 10 %")
	exigir(B.Balance.Topes.VidaMaxima <= 25, "vida máx. +25 %")
	exigir(B.Balance.Topes.DanioFisico <= 50, "daño +50 %")
end)

prueba("bardo: talentos sobre habilidades propias y ninguno de recarga en Cat II–IV", function()
	local arbol = T.Arbol.BardoBufon
	exigir(arbol and #arbol > 0, "sin árbol")
	for _, t in arbol do
		if t.Habilidad ~= "*" then
			local h
			for _, x in B.Habilidades do
				if x.Id == t.Habilidad then
					h = x
				end
			end
			exigir(h ~= nil, `{t.Id} apunta a {t.Habilidad}, que no existe`)
			exigir(not (t.Por.Recarga and h.Categoria >= 2), `{t.Id} acorta una recarga exacta`)
		else
			exigir(t.Por.Recarga == nil, `{t.Id} "*" no puede tocar recargas`)
		end
	end
end)

prueba("bardo: mando sin selector de postura; R1+→ corta la Danza (hito L)", function()
	local G = cargar("ReplicatedStorage/Configs/ControlesGamepad")
	local m = G.AccionesClase.BardoBufon
	exigir(m ~= nil, "el Bardo sigue con acciones de mando")
	exigir(m[1] == nil, "R1+↓ sin acción asignada (no hay posturas)")
	exigir(m[2] and m[2].Accion == "CancelarCanal", "R1+→: cancelar canal")
	for _, a in m do
		exigir(a.Interfaz ~= "Postura" and a.Accion ~= "CambiarPostura", "nada de posturas")
	end
	exigir(G.AccionesClase.Summoner[1].Interfaz == "Selector", "no pisa al Summoner")
	exigir(G.AccionesClase.Asesino[1].Accion == "Sigilo", "no pisa al Asesino")
end)
