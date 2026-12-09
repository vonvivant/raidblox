--!nocheck
-- El catálogo del Arquero contra el documento maestro
-- (RAIDBLOX_ARQUERO_PROMPT_MAESTRO_INTEGRADO.md).
--
-- Los nombres, calidades y categorías están copiados a mano del documento:
-- si alguien cambia la config sin cambiar el documento, esto falla.

local A = cargar("ReplicatedStorage/Configs/ArqueroConfig")

-- { Numero, Id, Nombre exacto, Calidad, Categoria } del documento, en orden.
local DOCUMENTO = {
	{ 1, "DisparoRapido", "Disparo Rápido (Tiro Básico)", "Comun", 1 },
	{ 2, "VolteretaEvasiva", "Voltereta Evasiva (Kiting)", "Inusual", 1 },
	{ 3, "FlechaConmocion", "Flecha de Conmoción (Slow)", "Inusual", 1 },
	{ 4, "DisparoPreciso", "Disparo Preciso (Cargado)", "Comun", 1 },
	{ 5, "FlechaPerforanteMenor", "Flecha Perforante Menor", "Inusual", 1 },
	{ 6, "DisparoRetroceso", "Disparo de Retroceso (Knockback)", "Inusual", 1 },
	{ 7, "AbanicoTresFlechas", "Abanico de Tres Flechas", "Comun", 1 },
	{ 8, "InstintoCazador", "Instinto de Cazador", "Comun", 1 },
	{ 9, "FlechaFuegoExplosiva", "Flecha de Fuego Explosiva (AoE)", "Rara", 2 },
	{ 10, "TrampaRedRaiz", "Trampa de Red Raíz (Control)", "Rara", 2 },
	{ 11, "FlechaHieloCongelante", "Flecha de Hielo Congelante", "Rara", 2 },
	{ 12, "DisparoMultitudinario", "Disparo Multitudinario (Ráfaga)", "Rara", 2 },
	{ 13, "FlechaVenenoPersistente", "Flecha de Veneno Persistente", "Rara", 2 },
	{ 14, "SaltoPendulo", "Salto de Péndulo (Gancho de Distancia)", "Rara", 2 },
	{ 15, "OjoHalcon", "Ojo de Halcón (Buff de Precisión)", "Rara", 2 },
	{ 16, "FlechaSilenciadora", "Flecha Silenciadora", "Rara", 2 },
	{ 17, "LluviaFlechas", "LLUVIA DE FLECHAS (Bombardeo AoE)", "Epica", 3 },
	{ 18, "DisparoPerforanteSupremo", "Disparo Perforante Supremo (Railgun de Flecha)", "Epica", 3 },
	{ 19, "FlechaElectricaCadena", "Flecha Eléctrica en Cadena", "Epica", 3 },
	{ 20, "MuroEstacas", "Muro de Estacas Defensivas", "Epica", 3 },
	{ 21, "ConcentracionZen", "Concentración Zen (Buff Defensivo/Ofensivo)", "Epica", 3 },
	{ 22, "FlechaSombraPerseguidora", "Flecha de Sombra Perseguidora", "Epica", 3 },
	{ 23, "BalizaMarcaje", "Baliza de Marcaje (Debuff de Grupo)", "Epica", 3 },
	{ 24, "DisparoDesarme", "Disparo de Desarme", "Epica", 3 },
	{ 25, "GranBombardeo", "EL GRAN BOMBARDEO BALÍSTICO (Tormenta Definitiva)", "Legendaria", 4 },
	{ 26, "FlechaJuicioCelestial", "FLECHA DEL JUICIO CELESTIAL (Ejecución a Distancia)", "Legendaria", 4 },
	{
		27,
		"DominioDistancia",
		"DOMINIO DE LA DISTANCIA ABSOLUTA (Inmunidad Cuerpo a Cuerpo)",
		"Legendaria",
		4,
	},
	{ 28, "RafagaMilSoles", "Ráfaga de Mil Soles (Daño Elemental Masivo)", "Legendaria", 4 },
	{ 29, "OjoCazaDioses", "El Ojo del Caza-Dioses (Precisión Absoluta)", "Legendaria", 4 },
	{ 30, "LegadoBosqueEterno", "El Legado del Bosque Eterno (Resurgimiento y Evasión)", "Legendaria", 4 },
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

prueba("arquero: exactamente 30, en el orden y con los nombres del documento", function()
	exigir(#A.Habilidades == 30, `hay {#A.Habilidades} habilidades, tienen que ser 30`)
	for i, fila in DOCUMENTO do
		local h = A.Habilidades[i]
		exigir(h ~= nil, `falta la habilidad {i}`)
		exigir(h.Numero == fila[1], `posición {i}: Numero {h.Numero}, tendría que ser {fila[1]}`)
		exigir(h.Id == fila[2], `posición {i}: {h.Id}, tendría que ser {fila[2]}`)
		exigir(h.Nombre == fila[3], `{h.Id} se llama "{h.Nombre}" y el documento dice "{fila[3]}"`)
		exigir(h.Calidad == fila[4], `{h.Id} es {h.Calidad} y el documento dice {fila[4]}`)
		exigir(h.Categoria == fila[5], `{h.Id} está en la categoría {h.Categoria}, el documento dice {fila[5]}`)
		exigir(h.Ref == string.format("ARCHER_%03d", i), `{h.Id} tiene Ref {h.Ref}`)
	end
end)

prueba("arquero: ids, números y referencias únicos", function()
	local ids, refs, nums = {}, {}, {}
	for _, h in A.Habilidades do
		exigir(not ids[h.Id], `id repetido {h.Id}`)
		exigir(not refs[h.Ref], `Ref repetida {h.Ref}`)
		exigir(not nums[h.Numero], `Numero repetido {h.Numero}`)
		ids[h.Id], refs[h.Ref], nums[h.Numero] = true, true, true
	end
end)

prueba("arquero: ocho, ocho, ocho y seis por categoría", function()
	local cuenta = { 0, 0, 0, 0 }
	for _, h in A.Habilidades do
		cuenta[h.Categoria] += 1
	end
	exigir(cuenta[1] == 8 and cuenta[2] == 8 and cuenta[3] == 8 and cuenta[4] == 6, "reparto 8/8/8/6")
	exigir(#A.Categorias == 4, "cuatro categorías (cuatro barras)")
end)

prueba("arquero: recargas del documento (2-3 s y 120/600/1200 exactos)", function()
	local exacta = { [2] = 120, [3] = 600, [4] = 1200 }
	for _, h in A.Habilidades do
		if h.Categoria == 1 then
			exigir(h.Cooldown >= 2 and h.Cooldown <= 3, `{h.Id}: {h.Cooldown} s fuera de 2-3 s`)
			exigir(not h.RecargaExacta, `{h.Id}: la categoría I no es exacta`)
		else
			exigir(h.Cooldown == exacta[h.Categoria], `{h.Id}: {h.Cooldown} s, el documento dice {exacta[h.Categoria]}`)
			exigir(h.RecargaExacta == true, `{h.Id}: la recarga tiene que ser exacta`)
		end
	end
end)

prueba("arquero: duraciones y porcentajes del documento", function()
	local slow = efecto(buscar("FlechaConmocion"), "Ralentizar")
	exigir(slow and slow.Porcentaje == 40 and slow.Duracion == 3, "Conmoción: -40 % durante 3 s")
	exigir(buscar("DisparoPreciso").Balistica.Tension.Minima == 0.8, "Disparo Preciso: 0,8 s de tensión")
	exigir(buscar("DisparoRetroceso").Balistica.Empuje == 4, "Retroceso: 4 studs")
	exigir(buscar("FlechaPerforanteMenor").Balistica.Penetracion == 1, "Perforante menor: dos enemigos")
	exigir(buscar("AbanicoTresFlechas").Balistica.Proyectiles == 3, "Abanico: tres flechas")
	exigir(buscar("FlechaFuegoExplosiva").Radio == 6, "Fuego: 6 studs")
	exigir(efecto(buscar("FlechaHieloCongelante"), "Inmovilizar").Duracion == 3, "Hielo: 3 s")
	exigir(buscar("DisparoMultitudinario").Balistica.Rafaga.Cantidad == 5, "Ráfaga: cinco flechas")
	exigir(efecto(buscar("FlechaVenenoPersistente"), "DanioTiempo").Duracion == 8, "Veneno: 8 s")
	local bono = efecto(buscar("OjoHalcon"), "Bono")
	exigir(bono and bono.Puntos == 35 and bono.Duracion == 10, "Ojo de Halcón: +35 pp 10 s")
	exigir(efecto(buscar("FlechaSilenciadora"), "Silenciar").Duracion == 3, "Silenciadora: 3 s")
	exigir(efecto(buscar("FlechaSilenciadora"), "Interrumpir") ~= nil, "Silenciadora interrumpe")
end)

prueba("arquero: los disparos piden arco o ballesta y dicen cuánta munición gastan", function()
	for _, h in A.Habilidades do
		if h.Balistica then
			exigir(h.RequiereArma ~= nil, `{h.Id} dispara pero no pide arma`)
			exigir(h.Balistica.Municion >= 1, `{h.Id} dispara sin gastar munición`)
			exigir(type(h.Balistica.MovilEnTension) == "boolean", `{h.Id}: política de movimiento`)
		end
	end
end)

prueba("arquero: toda pendiente está deshabilitada con su motivo, y ninguna otra", function()
	for _, h in A.Habilidades do
		if A.Pendientes[h.Id] then
			exigir(type(h.Deshabilitada) == "string", `{h.Id} es pendiente y no está deshabilitada`)
		else
			exigir(h.Deshabilitada == nil, `{h.Id} no es pendiente pero está deshabilitada`)
		end
	end
	for id in A.Pendientes do
		exigir(buscar(id) ~= nil, `Pendientes nombra {id}, que no existe`)
	end
end)

prueba("arquero: los perfiles de arma son coherentes", function()
	for nombre, p in A.Balance.Perfiles do
		exigir(p.Velocidad > 0 and p.Gravedad >= 0, `{nombre}: velocidad y gravedad`)
		exigir(p.Efectivo > 0 and p.Maximo > p.Efectivo, `{nombre}: alcances`)
		exigir(p.CaidaMinima > 0 and p.CaidaMinima <= 1, `{nombre}: caída de daño`)
	end
	exigir(A.Balance.Perfiles.Arco.Tension == true, "el arco se tensa")
	exigir(A.Balance.Perfiles.Ballesta.Tension == false, "la ballesta no se tensa")
end)

------------------------------------------------------------------ conexión

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local T = cargar("ReplicatedStorage/Configs/TalentosConfig")

prueba("arquero: la clase usa las 30 de ArqueroConfig en cuatro barras", function()
	local def = ClassConfig.Clases.Arquero
	exigir(def.Barras == 4, "cuatro barras")
	exigir(def.Habilidades == A.Habilidades, "las habilidades vienen de ArqueroConfig")
	exigir(#def.Habilidades == 30, "30, sin las viejas como extras")
	for _, vieja in { "Disparo", "DisparoCertero", "FlechaVenenosa" } do
		exigir(buscar(vieja) == nil, `la vieja {vieja} no puede seguir en el catálogo`)
	end
end)

prueba("arquero: los nueve talentos conservan sus ids (nadie pierde puntos)", function()
	local IDS = {
		"CuerdaTensa",
		"OjoFirme",
		"PonzonaEspesa",
		"ArcoAlto",
		"TiroLargo",
		"PunteriaFria",
		"VenenoPersistente",
		"LluviaCerrada",
		"AljabaLigera",
	}
	local arbol = T.Arbol.Arquero
	exigir(#arbol == 9, `el árbol tiene {#arbol}`)
	for i, id in IDS do
		exigir(arbol[i].Id == id, `talento {i}: {arbol[i].Id}, era {id}`)
	end
end)

prueba("arquero: ningún talento de recarga toca Cat II a IV", function()
	for _, t in T.Arbol.Arquero do
		if t.Por.Recarga then
			exigir(t.Habilidad ~= "*", `{t.Id} acorta todas las recargas`)
			exigir(buscar(t.Habilidad).Categoria == 1, `{t.Id} acorta una recarga exacta`)
		end
	end
end)

prueba("arquero: con el árbol lleno, la Cat I sigue en 2 s o más", function()
	local lleno = {}
	for _, t in T.Arbol.Arquero do
		lleno[t.Id] = T.MaximoPorTalento
	end
	for _, h in A.Habilidades do
		if h.Categoria == 1 then
			local m = T.Modificadores("Arquero", lleno, h.Id)
			local recarga = h.Cooldown * m.Recarga
			exigir(recarga >= 2 - 1e-9, `{h.Id}: {recarga} s con el árbol lleno`)
		end
	end
end)

prueba("arquero: habilitadas las 16 de Cat I y II y las ya hechas de Cat III; ninguna de IV", function()
	-- Hito E en curso: 017, 018, 019 y 022 primero; 020, 021, 023 y 024 después.
	local hechasIII = {
		LluviaFlechas = true,
		DisparoPerforanteSupremo = true,
		FlechaElectricaCadena = true,
		FlechaSombraPerseguidora = true,
		MuroEstacas = true,
		ConcentracionZen = true,
		BalizaMarcaje = true,
		DisparoDesarme = true,
	}
	for _, h in A.Habilidades do
		local habilitada = h.Deshabilitada == nil
		local esperada = h.Categoria <= 2
			or (h.Categoria == 3 and hechasIII[h.Id] == true and A.Pendientes[h.Id] == nil)
		if h.Categoria == 4 then
			esperada = false
		end
		exigir(habilitada == esperada, `{h.Id} (Cat {h.Categoria}): habilitada={habilitada}`)
	end
	exigir(#A.Habilidades == 30, "30")
end)
