--!nocheck
-- Los nueve talentos del Asesino, después de reapuntarlos el 07/12.
--
-- El progreso se guarda por id de talento: si un id cambia, los Asesinos
-- pierden los puntos gastados. Si un talento apunta a una habilidad que no
-- existe, compra algo que no hace nada. Y como el documento maestro fija las
-- recargas de Cat II–IV, ningún talento de recarga puede tocarlas.

local T = cargar("ReplicatedStorage/Configs/TalentosConfig")
local ClassConfig = cargar("ReplicatedStorage/Configs/ClassConfig")

local IDS_ORIGINALES = {
	"HojaFina",
	"DosisJusta",
	"PasoSilencioso",
	"GolpeDeGracia",
	"EntreCostillas",
	"VenenoLento",
	"SombraLarga",
	"SentenciaFirme",
	"ManosLimpias",
}

local function habilidad(clase: string, id: string)
	for _, h in ClassConfig.Clases[clase].Habilidades do
		if h.Id == id then
			return h
		end
	end
	return nil
end

prueba("talentos del Asesino: los mismos nueve ids, así nadie pierde puntos", function()
	local arbol = T.Arbol.Asesino
	exigir(#arbol == 9, `el árbol tiene {#arbol} talentos, tenían que seguir siendo 9`)
	for i, id in IDS_ORIGINALES do
		exigir(arbol[i].Id == id, `el talento {i} es {arbol[i].Id}, era {id}: cambiar el id borra el progreso`)
	end
end)

prueba("talentos de todas las clases: apuntan a habilidades que existen", function()
	for clase, arbol in T.Arbol do
		exigir(ClassConfig.Clases[clase] ~= nil, `hay un árbol para la clase {clase}, que no existe`)
		for _, t in arbol do
			if t.Habilidad ~= "*" then
				exigir(
					habilidad(clase, t.Habilidad) ~= nil,
					`{clase}/{t.Id} modifica {t.Habilidad}, que no es una habilidad de {clase}`
				)
			end
		end
	end
end)

prueba("talentos del Asesino: ninguno de recarga toca Cat II a IV", function()
	for _, t in T.Arbol.Asesino do
		if t.Por.Recarga and t.Habilidad ~= "*" then
			local h = habilidad("Asesino", t.Habilidad)
			exigir(
				h.Categoria == 1,
				`{t.Id} acorta la recarga de {h.Id} (Cat {h.Categoria}), que el documento fija exacta`
			)
		end
		if t.Habilidad == "*" then
			exigir(t.Por.Recarga == nil, `{t.Id} acorta todas las recargas, incluidas las exactas`)
		end
	end
end)

prueba("talentos del Asesino: con el árbol lleno, la Cat I sigue en 2 s o más", function()
	local lleno: { [string]: number } = {}
	for _, t in T.Arbol.Asesino do
		lleno[t.Id] = T.MaximoPorTalento
	end
	for _, h in ClassConfig.Clases.Asesino.Habilidades do
		if h.Categoria == 1 then
			local m = T.Modificadores("Asesino", lleno, h.Id)
			local recarga = h.Cooldown * m.Recarga
			exigir(recarga >= 2 - 1e-9, `{h.Id} recarga en {recarga} s con el árbol lleno, por debajo de 2 s`)
		end
	end
end)
