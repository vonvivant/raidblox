--!nocheck
-- Mago Elemental: registro de los ocho templos y contrato de altar
-- (ElementalTempleConfig). Hoy ninguno está habilitado: no hay ciudades ni
-- places reales para ellos y la prueba lo exige (nada de templos inventados).
-- Colocar, configurar y probar los altares es trabajo de mapa y de Studio.

local T = cargar("ReplicatedStorage/Configs/ElementalTempleConfig")
local M = cargar("ReplicatedStorage/Configs/MagoElementalConfig")
local ZoneConfig = cargar("ReplicatedStorage/Configs/ZoneConfig")

local ESPERADOS = {
	TEMPLE_FIRE = "FIRE",
	TEMPLE_AIR = "AIR",
	TEMPLE_EARTH = "EARTH",
	TEMPLE_WATER = "WATER",
	TEMPLE_LIGHTNING = "LIGHTNING",
	TEMPLE_LIFE = "LIFE",
	TEMPLE_DEATH = "DEATH",
	TEMPLE_POISON = "POISON",
}

prueba("templos: ocho registros, uno por elemento, inequívocos", function()
	local n = 0
	local porElemento = {}
	for id, t in T.Templos do
		n += 1
		exigir(ESPERADOS[id] == t.ElementId and t.TempleId == id, `{id}: elemento {t.ElementId}`)
		exigir(not porElemento[t.ElementId], `dos templos para {t.ElementId}`)
		porElemento[t.ElementId] = true
		exigir(T.DeElemento(t.ElementId) == t, `DeElemento({t.ElementId})`)
	end
	exigir(n == 8 and #T.Orden == 8, "tienen que ser ocho")
	for _, e in M.Orden do
		exigir(porElemento[e], `falta el templo de {e}`)
	end
end)

prueba("templos: ninguno inventa ciudad, Place ni posición (todos pendientes de colocar)", function()
	for id, t in T.Templos do
		exigir(t.Enabled == false and t.Estado == "PendingPlacement", `{id} figura habilitado sin mapa`)
		exigir(t.PlaceId == 0 and t.ZoneId == nil, `{id} tiene un place o zona sin decidir`)
		exigir(t.RadioInteraccion > 0 and t.RadioInteraccion <= 20, `{id}: radio de interacción`)
		exigir(t.PermiteEnCombate == false and t.RequiereVision == true, `{id}: política de combate/visión`)
	end
	for _, fila in T.Matriz() do
		exigir(fila.Registrado and not fila.PlaceConfigurado, `{fila.TempleId}: matriz`)
	end
	-- Sin templos habilitados la clase no se ofrece fuera de las pruebas
	-- (CombatManager.ElegirClase lo exige con AlgunoHabilitado).
	exigir(T.AlgunoHabilitado() == false, "figura un templo habilitado")
end)

prueba("altar: una etiqueta sola no legitima nada", function()
	local casos = {
		{ {}, "SIN_TEMPLE_ID" },
		{ { TempleId = 5 }, "SIN_TEMPLE_ID" },
		{ { TempleId = "TEMPLE_ICE", ElementId = "ICE" }, "TEMPLE_ID_DESCONOCIDO" },
		{ { TempleId = "TEMPLE_FIRE", ElementId = "AIR" }, "ELEMENTO_NO_COINCIDE" },
		{ { TempleId = "TEMPLE_FIRE", ElementId = "FIRE" }, "TEMPLO_DESHABILITADO" },
	}
	for i, c in casos do
		local t, motivo = T.ValidarAltar(c[1], "CiudadPrincipal", 123)
		exigir(t == nil and motivo == c[2], `caso {i}: {tostring(motivo)}`)
	end
end)

prueba("altar: habilitado solo en SU zona y SU place", function()
	-- Simula que el diseñador habilitó el templo de Fuego (copia y vuelve).
	local original = T.Templos.TEMPLE_FIRE
	local zona = next(ZoneConfig.Zonas)
	local copia = table.clone(original)
	copia.Enabled = true
	copia.Estado = "Enabled"
	copia.ZoneId = zona
	copia.PlaceId = 777
	T.Templos.TEMPLE_FIRE = copia
	local ok, err = pcall(function()
		local base = { TempleId = "TEMPLE_FIRE", ElementId = "FIRE" }
		local t = T.ValidarAltar(base, zona, 777)
		exigir(t == copia, "rechazó el altar legítimo")
		local _, m1 = T.ValidarAltar(base, zona, 778)
		exigir(m1 == "OTRO_PLACE", "aceptó otro place")
		local _, m2 = T.ValidarAltar(base, "OtraZona", 777)
		exigir(m2 == "OTRO_PLACE", "aceptó otra zona")
		local _, m3 = T.ValidarAltar({ TempleId = "TEMPLE_FIRE", ElementId = "FIRE", ZoneId = "Otra" }, zona, 777)
		exigir(m3 == "ZONA_NO_COINCIDE", "aceptó un altar con la zona cambiada")
		copia.PlaceId = 0
		local _, m4 = T.ValidarAltar(base, zona, 0)
		exigir(m4 == "SIN_PLACE", "aceptó un templo sin place")
	end)
	T.Templos.TEMPLE_FIRE = original
	exigir(ok, tostring(err))
end)

prueba("altares de prueba: fila propia, separados y con radio acotado", function()
	local P = T.Pruebas
	exigir(P.Separacion >= 6 and P.Radio > 0 and P.Radio <= 12, "altares de prueba mal configurados")
end)
