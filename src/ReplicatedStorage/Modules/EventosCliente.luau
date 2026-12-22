--!strict
-- EventosCliente: señales entre scripts del cliente (todos los LocalScripts
-- comparten este módulo). Ej.: el panel Personaje abre el selector de clase.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Modules.Signal)

local EventosCliente = {
	AbrirSelectorClase = Signal.new() :: Signal.Signal<>,
	SeleccionarCompanero = Signal.new() :: Signal.Signal<number?>,
	-- El botón "M" del minimapa (y la tecla M) abren o cierran el mapa del mundo.
	AlternarMapa = Signal.new() :: Signal.Signal<>,
	-- El Banquero de Clan abre la ventana de hermandad en la pestaña Banco.
	AbrirBancoHermandad = Signal.new() :: Signal.Signal<>,
	-- El mando (R1 + ↓ / →) abre o cierra un panel de la clase: el nombre es
	-- el `Interfaz` de ControlesGamepad (Summoner: "Selector", "Ordenes").
	AlternarInterfazClase = Signal.new() :: Signal.Signal<string>,
	-- La mochila soltó una poción sobre el HUD. Señal LOCAL: el servidor
	-- sigue validando la propiedad real del ítem al guardar la tarjeta.
	-- La posición está normalizada al espacio de AbsolutePosition.
	SoltarPocionEnBarra = Signal.new() :: Signal.Signal<string, Vector2>,
}

return EventosCliente
