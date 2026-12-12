--!strict
-- InterfazModal: qué interfaz del cliente tiene el mando ahora (solo en este
-- cliente). Lo marca el panel que se abre con el mando (SummonerUI, hito
-- K.2) y lo lee CombatClient: con una interfaz modal abierta, los botones
-- del mando son de ella (no usan habilidades ni cambian de barra, y soltar
-- R1 no abre el mapa). Comodidad del cliente: el servidor valida todo igual.

local InterfazModal = {}

local activa: string? = nil

function InterfazModal.Abrir(nombre: string)
	activa = nombre
end

-- Cierra solo si la que está abierta es esa (otra no se pisa).
function InterfazModal.Cerrar(nombre: string)
	if activa == nombre then
		activa = nil
	end
end

function InterfazModal.Activa(): string?
	return activa
end

return InterfazModal
