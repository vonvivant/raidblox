--!nocheck
local H = cargar("ReplicatedStorage/Configs/HealerConfig")
local C = cargar("ReplicatedStorage/Configs/ClassConfig")
local R = cargar("ReplicatedStorage/Modules/ReglasSanador")

prueba("sanador: 30 referencias, cuatro IDs históricos y 16 tarjetas iniciales", function()
	local ids = { "Castigo", "Sanar", "Renovar", "Plegaria" }
	local recargas = { [2] = 120, [3] = 600, [4] = 1200 }
	local categorias = { 0, 0, 0, 0 }
	exigir(C.Clases.Healer.Nombre == "Sanador" and #H.Habilidades == 30, "clase y catálogo")
	exigir(#C.HabilidadesDisponibles("Healer") == 30 and #C.BarrasPorDefecto("Healer") == 16, "catálogo y HUD")
	for i, h in H.Habilidades do
		local ref = string.format("HEALER_%03d", i)
		exigir(h.Id == (ids[i] or ref) and h.Ref == ref and h.Numero == i, h.Id)
		local c = math.ceil(i / 8)
		exigir(h.Categoria == c and h.CostoMana > 0, h.Id)
		categorias[c] += 1
		if c == 1 then
			exigir(h.Cooldown >= 2 and h.Cooldown <= 3 and not h.RecargaExacta, "recarga I")
		else
			exigir(h.Cooldown == recargas[c] and h.RecargaExacta, h.Id .. " recarga exacta")
		end
	end
	exigir(table.concat(categorias, "/") == "8/8/8/6", "distribución")
end)

prueba("sanador: prioridad estable y presupuesto limitado", function()
	exigir(R.Antes(0.25, 10, 0.6, 2) and R.Antes(0.25, 1, 0.25, 2), "prioridad")
	exigir(not R.Antes(0.25, 2, 0.25, 2) and not R.Antes(0.25, 3, 0.25, 2), "empates")
	exigir(R.Presupuesto(10, 4, 5) == 4 and R.Presupuesto(7, 20, -1) == 0, "topes")
end)

for esperados = 0, 3 do
	prueba("sanador: resurrección confirma una sola vez con " .. esperados .. " éxitos", function()
		local salidas = {}
		local cerrar = R.Resultados(3, function(n)
			table.insert(salidas, n)
		end)
		cerrar(3, esperados >= 3)
		cerrar(0, true)
		cerrar(1, esperados >= 1)
		cerrar(1, esperados < 1)
		exigir(#salidas == 0, "espera todas las reservas válidas")
		cerrar(2, esperados >= 2)
		cerrar(2, false)
		exigir(#salidas == 1 and salidas[1] == esperados, "resumen tanto de fallos como de éxitos")
	end)
end
