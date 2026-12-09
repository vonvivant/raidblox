--!nocheck
-- Munición del Arquero en la economía (hito C, decisión del propietario del
-- 08/12): el Comerciante de Excedentes vende Flecha a 2 y Virote a 3.
--
-- La compra usa el flujo IVendor de siempre (NpcManager.comprar): cantidad
-- de 1 a 99, saldo verificado, AddItem todo-o-nada y cobro sin yields en el
-- medio (contrato en tests/estaticas.py). Acá se prueba lo que es dato: las
-- ofertas, que no haya ganancia comprando y revendiendo, y que la munición
-- entre en el inventario por pilas.

local N = cargar("ReplicatedStorage/Configs/NpcArquetiposConfig")
local I = cargar("ReplicatedStorage/Configs/ItemCatalog")
local R = cargar("ReplicatedStorage/Configs/RazasConfig")

local function oferta(arquetipo, itemId)
	for _, o in arquetipo.Vende or {} do
		if o.ItemId == itemId then
			return o
		end
	end
	return nil
end

prueba("economía: el Comerciante de Excedentes vende Flecha a 2 y Virote a 3", function()
	local ce = N.Arquetipos.ComercianteExcedentes
	exigir(ce.Numero == 17, "es el #17")
	exigir(table.find(ce.Interfaces, "IVendor") ~= nil, "por IVendor")
	local f, v = oferta(ce, "Flecha"), oferta(ce, "Virote")
	exigir(f and f.Precio == 2 and f.Moneda == nil, "Flecha a 2 de oro")
	exigir(v and v.Precio == 3 and v.Moneda == nil, "Virote a 3 de oro")
	exigir(not f.Rotativa and not v.Rotativa, "siempre a la venta")
	exigir(oferta(ce, "PicoHierro") and oferta(ce, "HozHierro"), "lo que ya vendía sigue")
end)

prueba("economía: el PrecioVenta de la munición no cambió", function()
	exigir(I.Flecha.PrecioVenta == 1 and I.Virote.PrecioVenta == 1, "PrecioVenta 1")
end)

prueba("economía: nadie gana oro comprando munición y revendiéndola", function()
	local mejorBonus = 0
	for _, r in R.Razas do
		mejorBonus = math.max(mejorBonus, r.BonusVenta)
	end
	for _, itemId in { "Flecha", "Virote" } do
		local precioMinimo = math.huge
		for _, a in N.Arquetipos do
			local o = oferta(a, itemId)
			if o and o.Moneda == nil then
				precioMinimo = math.min(precioMinimo, o.Precio)
			end
		end
		exigir(precioMinimo < math.huge, `{itemId} se vende en algún lado`)
		for id, a in N.Arquetipos do
			local compra = a.Compra
			if compra and table.find(compra.Tipos, I[itemId].Tipo) then
				-- Igual que NpcManager.vender + RazasConfig: floor por unidad,
				-- después el bonus de raza sobre el total (99 unidades).
				local pago = math.floor(math.floor(I[itemId].PrecioVenta * compra.Factor) * 99 * (1 + mejorBonus))
				exigir(pago < precioMinimo * 99, `{id} paga {pago} por 99 {itemId} que cuestan {precioMinimo * 99}`)
			end
		end
	end
end)

prueba("economía: una compra máxima entra en una sola pila", function()
	-- NpcManager limita cada compra a 99; la pila de munición es de 200.
	exigir(I.Flecha.Apilable and I.Flecha.MaxStack >= 99, "Flecha apilable")
	exigir(I.Virote.Apilable and I.Virote.MaxStack >= 99, "Virote apilable")
end)
