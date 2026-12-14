--!nocheck
-- Paladín (13/12): catálogo de 30 contra el contrato del prompt maestro,
-- disponibilidad sin equipar, barras 6×16 y ausencia de daño ofensivo.

local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")
local P = cargar("ReplicatedStorage/Configs/PaladinConfig")
local B = cargar("ReplicatedStorage/Configs/PaladinBalanceConfig")
local BV = cargar("ReplicatedStorage/Modules/BarrasVisuales")
local ItemCatalog = cargar("ReplicatedStorage/Configs/ItemCatalog")
local VisualConfig = cargar("ReplicatedStorage/Configs/VisualConfig")

local NOMBRES = {
	"Guardia Devota",
	"Escudo de Fe",
	"Interposición Rápida",
	"Bendición de Vitalidad",
	"Imposición de Manos Menor",
	"Postura del Bastión",
	"Purificación Sagrada Menor",
	"Provocación Protectora",
	"Barrera de los Justos",
	"Manto de Gracia",
	"Vínculo del Custodio",
	"Consagración Protectora",
	"Resurrección Sagrada",
	"Juramento de Guardia",
	"Égida de Luz",
	"Expiación Protectora",
	"Bastión Inquebrantable",
	"Alas de Custodia",
	"Voto de Sacrificio",
	"Llama de Redención",
	"Ciudadela de la Fe",
	"Corazón de Mártir",
	"Guardia de los Caídos",
	"Égida Celestial",
	"Avatar del Protector Absoluto",
	"Resurrección Masiva Sagrada",
	"Cúpula de Salvación",
	"Juramento de Eternidad",
	"Milagro de la Última Luz",
	"El Legado del Primer Paladín",
}

local PARAMETRO = {
	PA_Guardia = "Bloqueo",
	PA_Escudo = "Escudo",
	PA_Redireccion = "Redireccion",
	PA_VidaMax = "VidaMax",
	PA_Cura = "Cura",
	PA_Mitigacion = "Reduccion",
	PA_Limpiar = "Limpiar",
	PA_Zona = "Zona",
	PA_Cupula = "Prevencion",
	PA_Prevencion = "Prevencion",
	PA_GuardiaCaidos = "Guardia",
	PA_Alas = "Alas",
	PA_Avatar = "AmpEscudos",
	PA_Legado = "AmpEscudos",
	PA_Revivir = "Revive",
}

prueba("paladín: 30 SkillIds únicos en orden estable 1..30 y nombres del contrato", function()
	exigir(#P.Habilidades == 30, `{#P.Habilidades} habilidades`)
	for i, h in P.Habilidades do
		local id = string.format("PALADIN_%03d", i)
		exigir(h.Id == id and h.Numero == i and h.Ref == id, `posición {i}: {h.Id}`)
		exigir(h.Nombre == NOMBRES[i], `{id}: «{h.Nombre}», el contrato dice «{NOMBRES[i]}»`)
		exigir(P.Indice(id) == i, `{id}: índice`)
	end
	exigir(P.Resurrecciones.Individual == "PALADIN_013" and P.Resurrecciones.Masiva == "PALADIN_026", "resurrecciones")
	exigir(
		P.Entradas.PALADIN_013.Handler == "PA_Revivir" and P.Entradas.PALADIN_026.Handler == "PA_Revivir",
		"las dos resurrecciones son las únicas que reviven"
	)
	for id, e in P.Entradas do
		if id ~= "PALADIN_013" and id ~= "PALADIN_026" then
			exigir(e.Handler ~= "PA_Revivir", `{id} revive y no es una resurrección del diseño`)
		end
	end
end)

prueba("paladín: categorías 8/8/8/6 y recargas I 2-3 s, II 120, III 600, IV 1200 exactas", function()
	local cuenta = { 0, 0, 0, 0 }
	for _, h in P.Habilidades do
		cuenta[h.Categoria] += 1
		if h.Categoria == 1 then
			exigir(h.Cooldown >= 2 and h.Cooldown <= 3 and not h.RecargaExacta, `{h.Id}: recarga {h.Cooldown}`)
		else
			exigir(h.Cooldown == P.RecargaCategoria[h.Categoria] and h.RecargaExacta, `{h.Id}: recarga {h.Cooldown}`)
			exigir(h.Cooldown >= ClassConfig.CooldownLargo, `{h.Id}: tiene que persistir (CooldownsLargos)`)
		end
	end
	exigir(cuenta[1] == 8 and cuenta[2] == 8 and cuenta[3] == 8 and cuenta[4] == 6, table.concat(cuenta, "/"))
	exigir(P.Habilidades[13].Cooldown == 120 and P.Habilidades[26].Cooldown == 1200, "recargas de las resurrecciones")
end)

prueba("paladín: ninguna habilidad hace daño ni dispara proyectiles", function()
	for _, h in P.Habilidades do
		for _, e in h.Efectos do
			exigir(e.Tipo ~= "Danio" and e.Tipo ~= "DanioTiempo", `{h.Id} hace daño`)
		end
		exigir(h.Balistica == nil and h.Zona == nil, `{h.Id} dispara`)
		local v = VisualConfig[h.Id]
		exigir(v ~= nil and v.Proyectil == nil, `{h.Id}: visual con proyectil o sin visual`)
		if h.Objetivo == "Enemigo" then
			exigir(h.Id == "PALADIN_008", `{h.Id} apunta a un enemigo`)
			exigir(#h.Efectos == 1 and h.Efectos[1].Tipo == "Provocar", "la provocación no puede golpear")
		end
	end
end)

prueba("paladín: cada habilidad tiene ficha con costos explícitos y su mecánica", function()
	for _, h in P.Habilidades do
		local f = B.Fichas[h.Id]
		exigir(f ~= nil, `{h.Id} sin balance`)
		exigir(f.Fe == math.floor(f.Fe) and f.Fe >= 0 and f.Fe <= B.MaxFe, `{h.Id}: costo de Fe {f.Fe}`)
		exigir(
			f.FeAmp == math.floor(f.FeAmp) and f.FeAmp >= 0 and f.FeAmp + f.Fe <= B.MaxFe,
			`{h.Id}: amplificación {f.FeAmp}`
		)
		exigir(f.FeAmpPor >= 0, `{h.Id}: bonus de Fe`)
		exigir(
			h.CostoMana == f.Mana and h.Cooldown == f.Cooldown and h.TiempoCasteo == f.Casteo,
			`{h.Id}: catálogo ≠ balance`
		)
		local e = P.Entradas[h.Id]
		if e.Handler == "Motor" then
			exigir(#h.Efectos > 0 and h.Especial == nil, `{h.Id}: del motor sin efectos`)
		else
			exigir(h.Especial == e.Handler and h.ResuelveEspecial, `{h.Id}: especial`)
			if e.Handler == "PA_Party" then
				exigir(f.Escudo or f.Reduccion or f.Cura or f.Limpiar, `{h.Id}: grupo sin efecto`)
				exigir(f.Radio and f.Radio > 0, `{h.Id}: grupo sin radio`)
			else
				local param = PARAMETRO[e.Handler]
				exigir(param ~= nil, `{h.Id}: manejador desconocido {e.Handler}`)
				exigir(f[param] ~= nil, `{h.Id}: a {e.Handler} le falta {param}`)
			end
		end
		exigir(h.MismaInstancia == true, `{h.Id}: sin MismaInstancia`)
		if f.Escudo then
			exigir(f.Escudo.Max > 0 and f.Escudo.Max <= 1000 and f.Escudo.Duracion <= 15, `{h.Id}: escudo sin tope`)
		end
		if f.Redireccion then
			exigir(f.Redireccion.Porcentaje > 0 and f.Redireccion.Porcentaje <= 0.7, `{h.Id}: redirección`)
			exigir(f.Redireccion.Presupuesto > 0 and f.Redireccion.Presupuesto <= 2, `{h.Id}: presupuesto`)
		end
	end
	exigir(B.Fichas.PALADIN_001.RequiereEscudo == true, "la Guardia Devota exige escudo")
	for id, f in B.Fichas do
		if id ~= "PALADIN_001" then
			exigir(not f.RequiereEscudo, `{id} exige escudo físico`)
		end
	end
	exigir(
		B.Fichas.PALADIN_013.Revive.Hp == 0.4 and B.Fichas.PALADIN_026.Revive.Hp == 0.75,
		"porcentajes provisionales del diseño"
	)
	exigir(B.Fichas.PALADIN_026.Revive.Max >= 2 and B.Fichas.PALADIN_013.Revive.Max == 1, "individual vs masiva")
end)

prueba("paladín: 30/30 disponibles sin equipar; 16 tarjetas iniciales 4 por categoría", function()
	local def = ClassConfig.Clases.Paladin
	exigir(def and def.Habilidades == P.Habilidades and table.find(ClassConfig.Orden, "Paladin"), "clase")
	exigir(def.Elemental == nil and def.BarrasDerivadas == nil, "el Paladín no tiene vistas especiales")
	local disp = ClassConfig.HabilidadesDisponibles("Paladin")
	exigir(#disp == 30, `{#disp} disponibles`)
	local ini = ClassConfig.BarrasPorDefecto("Paladin")
	exigir(#ini == 16, `{#ini} iniciales`)
	local por = { 0, 0, 0, 0 }
	for _, id in ini do
		por[P.Habilidades[P.Indice(id)].Categoria] += 1
	end
	exigir(por[1] == 4 and por[2] == 4 and por[3] == 4 and por[4] == 4, table.concat(por, "/"))
	for _, h in P.Habilidades do
		exigir(BV.Ejecutable("Paladin", h.Id, 3, disp), `{h.Id} no ejecutable desde una barra`)
		exigir(BV.Indice("Paladin", h.Id) == h.Numero, `{h.Id}: índice de UsarHabilidad`)
	end
end)

prueba("paladín: escudo físico de mano secundaria disponible", function()
	local e = ItemCatalog[B.EscudoInicial]
	exigir(e and e.TipoArma == B.TipoEscudo and e.SlotEquipo == "ArmaSecundaria", "escudo inicial")
	exigir(ClassConfig.Clases.Paladin.Recurso == "Maná", "el maná sigue siendo el recurso común")
end)
