--!nocheck
-- Profeta (25/12, antes Buffer): el catálogo de 30 contra la orden, la clase,
-- los talentos y la migración v8 -> v9 (docs/profeta.md).

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local P = cargar("ReplicatedStorage/Configs/ProfetaConfig")
local B = cargar("ReplicatedStorage/Configs/ProfetaBalanceConfig")
local TalentosConfig = cargar("ReplicatedStorage/Configs/TalentosConfig")
local SummonerConfig = cargar("ReplicatedStorage/Configs/SummonerConfig")
local M = cargar("ServerScriptService/Systems/MigracionesDatos")
local GameConfig = cargar("ReplicatedStorage/Configs/GameConfig")
local V = GameConfig.Datos.VersionEsquema

local NOMBRES = {
	"Golpe Rúnico",
	"Bendición de Fuerza",
	"Bendición de Sabiduría",
	"Bendición de Fortaleza",
	"Bendición de Resistencia Mágica",
	"Bendición de Agilidad",
	"Bendición de Precisión",
	"Bendición de Vitalidad",
	"Aura de Fuerza",
	"Aura de Protección",
	"Inspiración",
	"Aura de Celeridad",
	"Aura de Concentración",
	"Aura de Resistencia Elemental",
	"Bendición del Guerrero",
	"Bendición del Hechicero",
	"Aura de Supremacía Física",
	"Aura de Supremacía Arcana",
	"Aura de la Fortaleza Eterna",
	"Aura de Renovación Espiritual",
	"Purificación Colectiva",
	"Consagración de Batalla",
	"Profecía de Supervivencia",
	"Revelación del Destino",
	"Avatar del Profeta",
	"Profecía de la Victoria",
	"Bendición de los Inmortales",
	"Comunión Divina",
	"Pacto de la Eternidad",
	"El Legado del Primer Profeta",
}

local function finito(x)
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

local function porId()
	local t = {}
	for _, x in P.Habilidades do
		t[x.Id] = x
	end
	return t
end

local DIEZ = {
	"Might",
	"Shield",
	"Wind Walk",
	"Concentration",
	"Focus",
	"Mental Shield",
	"Kiss of Eva",
	"Regeneration",
	"Resist Aqua",
	"Acumen",
	"Haste",
	"Death Whisper",
	"Guidance",
	"Bless the Body",
	"Bless the Soul",
	"Berserker Spirit",
	"Magic Barrier",
	"Agility",
	"Invigor",
	"Vitalize",
	"Return",
	"Resist Fire",
	"Resist Wind",
	"Resist Poison",
	"Resist Shock",
	"Holy Weapon",
	"Greater Might",
	"Greater Shield",
	"Elemental Protection",
	"Arcane Protection",
	"Divine Protection",
	"Counter Critical",
}

prueba("profeta: 30 del catálogo (8/8/8/6, 6 legendarias) y 32 de 10 min", function()
	local h = P.Habilidades
	exigir(#h == 30 + #DIEZ, `son {#h}`)
	local porCat = { 0, 0, 0, 0, 0 }
	for i, x in h do
		exigir(x.Id == string.format("PROFETA_%03d", i), `{i}: {x.Id}`)
		local esperado = if i <= 30 then NOMBRES[i] else DIEZ[i - 30]
		exigir(x.Nombre == esperado, `{x.Id}: {x.Nombre}`)
		porCat[x.Categoria] += 1
		exigir((x.Calidad == "Legendaria") == (x.Categoria == 4), `{x.Id}: calidad`)
		exigir((i > 30) == (x.Categoria == 5), `{x.Id}: categoría {x.Categoria}`)
	end
	exigir(porCat[1] == 8 and porCat[2] == 8 and porCat[3] == 8 and porCat[4] == 6, "no es 8/8/8/6")
	exigir(porCat[5] == 32, "32 de 10 min")
	local def = ClassConfig.Clases.Profeta
	exigir(def.Barras == 4 and def.CategoriasExtra[5] ~= nil, "la V no tiene barra propia")
	local defecto = ClassConfig.BarrasPorDefecto("Profeta")
	for _, id in defecto do
		exigir(tonumber(string.sub(id, -3)) <= 30, `{id} en las barras por defecto`)
	end
end)

prueba("profeta: las de 10 min, sus fichas y reglas", function()
	local p = porId()
	for i = 31, 62 do
		local id = string.format("PROFETA_%03d", i)
		local x = p[id]
		exigir(x.ObjetivoLibre == true and x.Rango == B.AlcanceDiez, `{id}: objetivo`)
		exigir(x.Radio == B.RadioDiez and not x.RecargaExacta, `{id}: radio/recarga`)
		if id == "PROFETA_050" then
			exigir(x.Especial == "PR_Vitalizar" and x.Cooldown == B.Vitalizar.Recarga, "Vitalize")
		elseif id == "PROFETA_051" then
			exigir(x.Especial == "PR_Retorno" and x.TiempoCasteo == B.Retorno.Casteo, "Return")
		else
			local f = B.Diez[id]
			exigir(f and x.Especial == "PR_Diez" and x.Cooldown == B.RecargaDiez, `{id}: ficha`)
			exigir(x.CostoMana == f.Costo and f.Costo > 0, `{id}: costo`)
			exigir(f.Componentes.RegenMana == nil, `{id}: maná a otros`)
			for fam, v in f.Componentes do
				exigir(finito(v) and v > 0, `{id} {fam}`)
			end
		end
	end
	exigir(B.DuracionDiez == 600, "10 minutos")
	exigir(
		B.Diez.PROFETA_057.Excluye == "PROFETA_058" and B.Diez.PROFETA_058.Excluye == "PROFETA_057",
		"Greater excluyentes"
	)
	exigir(
		B.Diez.PROFETA_046.Componentes.Pen_Defensa > 0 and B.Diez.PROFETA_046.Componentes.Pen_Evasion > 0,
		"Berserker resta"
	)
	-- Ninguna de 10 min entra en el Avatar ni en el Pacto (no son bendiciones de la orden).
	for i = 31, 62 do
		local id = string.format("PROFETA_%03d", i)
		exigir(not B.Avatar.Potencia[id] and not B.Pacto.Elegibles[id], `{id}: Avatar/Pacto`)
	end
end)

prueba("profeta: recargas, costos, alcances y manejadores", function()
	for _, x in P.Habilidades do
		if x.Categoria == 5 then
			continue
		elseif x.Categoria == 1 then
			exigir(x.Cooldown >= 2 and x.Cooldown <= 3 and not x.RecargaExacta, `{x.Id}: {x.Cooldown}`)
		else
			local esperado = ({ 120, 600, 1200 })[x.Categoria - 1]
			exigir(x.Cooldown == esperado and x.RecargaExacta == true, `{x.Id}: {x.Cooldown}`)
			exigir(x.Cooldown >= ClassConfig.CooldownLargo, `{x.Id}: no sobreviviría a morir`)
		end
		exigir(finito(x.CostoMana) and x.CostoMana > 0, `{x.Id}: costo`)
		exigir(x.TiempoCasteo == 0, `{x.Id}: casteo`)
		exigir(x.MismaInstancia == true, `{x.Id}: instancia`)
		if x.Id ~= "PROFETA_001" then
			exigir(type(x.Especial) == "string" and string.sub(x.Especial, 1, 3) == "PR_", `{x.Id}: manejador`)
			exigir(x.ResuelveEspecial == true, `{x.Id}: resuelve`)
		end
	end
	local p = porId()
	local g = p.PROFETA_001
	local e = g.Efectos[1]
	exigir(g.CostoMana == 3 and g.Cooldown == 2 and g.Rango == 30 and g.Objetivo == "Enemigo", "Golpe Rúnico")
	exigir(e.Escuela == "Magico" and e.Base == 9 and e.Escala == "Poder" and e.Factor == 0.7, "daño histórico")
	for i = 2, 8 do
		local x = p[string.format("PROFETA_%03d", i)]
		exigir(x.Rango == 40 and x.ObjetivoLibre == true and x.Especial == "PR_Bendicion", `{x.Id}: individual`)
	end
end)

prueba("profeta: magnitudes y duraciones de la orden", function()
	local F = B.Fichas
	local function c(id, fam, v)
		exigir(F[id].Componentes[fam] == v, `{id} {fam}: {tostring(F[id].Componentes[fam])}`)
	end
	c("PROFETA_002", "Ataque", 15)
	c("PROFETA_003", "Poder", 15)
	c("PROFETA_004", "DefensaFisica", 15)
	c("PROFETA_005", "ResMagica", 15)
	c("PROFETA_006", "VelMovimiento", 10)
	c("PROFETA_006", "Evasion", 0.05)
	c("PROFETA_007", "Precision", 0.10)
	c("PROFETA_008", "VidaMax", 10)
	c("PROFETA_008", "RegenVida", 15)
	c("PROFETA_009", "Ataque", 20)
	c("PROFETA_010", "DefensaFisica", 25)
	c("PROFETA_011", "Poder", 30)
	c("PROFETA_013", "Eficiencia", 10)
	c("PROFETA_013", "RegenMana", 20)
	c("PROFETA_014", "ResElemental", 0.20)
	c("PROFETA_017", "CritFisico", 0.10)
	c("PROFETA_019", "VidaMax", 15)
	c("PROFETA_020", "RegenMana", 30)
	c("PROFETA_021", "ReduccionDebuff", 25)
	c("PROFETA_022", "DanioFinal", 15)
	c("PROFETA_023", "Mitigacion", 15)
	c("PROFETA_024", "CritTodo", 0.10)
	c("PROFETA_026", "Ataque", 35)
	c("PROFETA_027", "VidaMax", 25)
	c("PROFETA_028", "Eficiencia", 30)
	c("PROFETA_028", "RegenMana", 50)
	for id, d in { PROFETA_009 = 600, PROFETA_010 = 600, PROFETA_012 = 600, PROFETA_013 = 600, PROFETA_014 = 600 } do
		exigir(F[id].Duracion == d, `{id}: {F[id].Duracion}`)
	end
	for _, id in { "PROFETA_017", "PROFETA_018", "PROFETA_019", "PROFETA_020" } do
		exigir(F[id].Duracion == 900, `{id}: 15 min`)
	end
	exigir(F.PROFETA_011.Duracion == 45 and F.PROFETA_011.Radio == 25, "Inspiración 45 s, 25 studs")
	exigir(B.Inspiracion.CuraBase == 10 and B.Inspiracion.CuraFactor == 0.5, "cura histórica")
	exigir(B.Avatar.Duracion == 30 and B.Avatar.Magnitud == 1.25 and B.Avatar.Alcance == 1.5, "Avatar")
	exigir(B.Pacto.Ventana == 30 and B.Pacto.Extension == 0.5 and B.Pacto.Radio == 50, "Pacto")
	exigir(B.Legado.Duracion == 45 and B.Legado.Radio == 60, "Legado")
	exigir(B.Purificacion.Maximo == 3, "purifica 3")
	-- El maná: la regeneración solo en 013/020/028/030 (y la aplica el manager solo al emisor).
	for id, f in F do
		if f.Componentes.RegenMana then
			exigir(id == "PROFETA_013" or id == "PROFETA_020" or id == "PROFETA_028", `{id} regenera maná`)
		end
		exigir(f.Componentes.Mana == nil, `{id}: maná a otros`)
	end
	-- Ni las auras de 600/900 s ni las legendarias entran en el Avatar ni el Pacto.
	for id in B.Avatar.Potencia do
		local f = F[id]
		exigir(f and f.Duracion <= 45, `{id}: el Avatar potencia un aura larga`)
		exigir(B.Pacto.Elegibles[id], `{id}: Avatar y Pacto distintos`)
	end
	exigir(B.Topes.Eficiencia == 50, "el descuento nunca pasa del 50 %")
end)

prueba("profeta: una sola profesión (Buffer -> Profeta), mismas estadísticas", function()
	exigir(ClassConfig.Clases.Buffer == nil, "el Buffer sigue siendo una clase aparte")
	local def = ClassConfig.Clases.Profeta
	exigir(def and def.Habilidades == P.Habilidades, "clase")
	exigir(table.find(ClassConfig.Orden, "Profeta") and not table.find(ClassConfig.Orden, "Buffer"), "selector")
	local b = def.Base
	exigir(
		b.Vida == 105 and b.Mana == 120 and b.RegenMana == 5 and b.Ataque == 8 and b.Poder == 12 and b.Defensa == 9,
		"base"
	)
	exigir(
		def.PorNivel.Vida == 11 and def.PorNivel.Poder == 2 and def.MultiplicadorAmenaza == 1,
		"crecimiento y amenaza"
	)
	exigir(ClassConfig.Canonica("Buffer") == "Profeta" and ClassConfig.Canonica("Profeta") == "Profeta", "alias")
	for _, otro in { "buffer", "Buffer ", "BufferBase", "Summoner", "Debuffer" } do
		exigir(ClassConfig.Canonica(otro) == otro, `tradujo {otro}`)
	end
	-- El Buffer del Summoner sigue siendo suyo.
	local hay = false
	for _, h in SummonerConfig.Habilidades do
		hay = hay or h.Id == "InvocarBuffer"
	end
	exigir(hay, "tocó la entidad Buffer del Summoner")
	for viejo, nuevo in P.Legado do
		exigir(ClassConfig.HabilidadCanonica("Profeta", viejo) == nuevo, `{viejo}`)
	end
	exigir(ClassConfig.HabilidadCanonica("Summoner", "AuraFuerza") == "AuraFuerza", "solo el Profeta")
end)

prueba("profeta: talentos con los mismos ids, apuntando a habilidades que existen", function()
	local arbol = TalentosConfig.Arbol.Profeta
	exigir(arbol and TalentosConfig.Arbol.Buffer == nil, "árbol")
	local p = porId()
	local esperados = { RunaAfilada = true, AuraAmplia = true, EscudoRunico = true, PalabrasJustas = true }
	for _, t in arbol do
		esperados[t.Id] = nil
		exigir(t.Habilidad == "*" or p[t.Habilidad], `{t.Id} apunta a {t.Habilidad}`)
	end
	exigir(next(esperados) == nil, "se perdió un talento del Buffer")
end)

local function perfilBufferV8()
	return {
		Version = 8,
		Clase = "Buffer",
		Nivel = 33,
		Experiencia = 1234,
		Oro = 99,
		Talentos = { RunaAfilada = 2 },
		Inventario = { Slots = { { ItemId = "PocionVida", Cantidad = 3 } } },
		BarrasPorClase = { Buffer = { "GolpeRunico", "AuraFuerza", "PocionVida" }, Summoner = { "InvocarBuffer" } },
		BarrasVisualesPorClase = {
			Buffer = {
				Version = 1,
				Visibles = 1,
				Barras = { ["1"] = { ["1"] = "Inspiracion", ["2"] = "AuraProteccion" } },
			},
		},
		CooldownsLargos = { Inspiracion = 5000, ["bando:cambio"] = 7 },
	}
end

prueba("migraciones: v8 -> v9 pasa el Buffer a Profeta sin perder nada", function()
	local d = perfilBufferV8()
	M.Migrar(d, V)
	exigir(d.Version == V and d.Clase == "Profeta", `quedó {tostring(d.Clase)}`)
	exigir(d.Nivel == 33 and d.Experiencia == 1234 and d.Oro == 99 and d.Talentos.RunaAfilada == 2, "progreso")
	exigir(d.Inventario.Slots[1].ItemId == "PocionVida", "inventario")
	local b = d.BarrasPorClase.Profeta
	exigir(b[1] == "PROFETA_001" and b[2] == "PROFETA_009" and b[3] == "PocionVida", "barras")
	exigir(d.BarrasPorClase.Buffer == nil and d.BarrasPorClase.Summoner[1] == "InvocarBuffer", "Summoner intacto")
	local f = d.BarrasVisualesPorClase.Profeta.Barras["1"]
	exigir(f["1"] == "PROFETA_011" and f["2"] == "PROFETA_010", "barras visuales")
	exigir(d.CooldownsLargos.PROFETA_011 == 5000 and d.CooldownsLargos.Inspiracion == nil, "recarga")
	exigir(d.CooldownsLargos["bando:cambio"] == 7, "otra recarga")
end)

prueba("migraciones: v8 -> v9 idempotente, mixto y corrupto", function()
	local d = perfilBufferV8()
	M.Migrar(d, V)
	local b1 = table.concat(d.BarrasPorClase.Profeta, ",")
	d.Version = 8
	M.Migrar(d, V)
	exigir(table.concat(d.BarrasPorClase.Profeta, ",") == b1, "dos pasadas")
	-- Mixto: ya había barras del Profeta.
	local m = perfilBufferV8()
	m.BarrasPorClase.Profeta = { "PROFETA_003" }
	m.BarrasVisualesPorClase.Profeta = { Version = 1, Visibles = 1, Barras = { ["1"] = { ["1"] = "PROFETA_020" } } }
	M.Migrar(m, V)
	exigir(m.BarrasPorClase.Profeta[1] == "PROFETA_003" and m.BarrasPorClase._Legado_Buffer, "no pisa")
	local fv = m.BarrasVisualesPorClase.Profeta.Barras["1"]
	exigir(fv["1"] == "PROFETA_020" and fv["2"] == "PROFETA_010", "llena huecos")
	exigir(table.find(m.BarrasVisualesPorClase._Legado_Buffer.Sobrantes, "PROFETA_011"), "guarda lo que no entra")
	-- Recargas: la más tardía; lo corrupto se descarta.
	local r = perfilBufferV8()
	r.CooldownsLargos = { Inspiracion = 4000, PROFETA_011 = 6000, AuraFuerza = 0 / 0, AuraProteccion = math.huge }
	M.Migrar(r, V)
	exigir(r.CooldownsLargos.PROFETA_011 == 6000, "más tardía")
	exigir(r.CooldownsLargos.PROFETA_009 == nil and r.CooldownsLargos.PROFETA_010 == nil, "corrupto")
	-- Otras clases no se tocan.
	for _, clase in { "Summoner", "buffer", "Healer", "Archimago" } do
		local o = perfilBufferV8()
		o.Clase = clase
		M.Migrar(o, V)
		exigir(o.Clase == clase, `{clase} quedó {o.Clase}`)
	end
end)
