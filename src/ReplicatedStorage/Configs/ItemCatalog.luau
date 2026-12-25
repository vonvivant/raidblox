--!strict
-- ItemCatalog: definición de cada ítem del juego. El servidor siempre busca
-- precios, stacks y slots acá; nunca confía en lo que mande el cliente.
-- Este catálogo es mínimo: se amplía en la Fase 3 (rarezas) y Fase 4 (crafteo).

local Types = require(script.Parent.Parent.Shared.Types)

export type TipoItem = "Material" | "Consumible" | "Equipo" | "Herramienta" | "Cosmetico"

export type TipoHerramienta = "Pico" | "Hoz" | "Cana"

-- Tipo de un arma. Lo miran las habilidades que piden un arma concreta
-- (Habilidad.RequiereArma): las del Asesino piden Daga o DagaDoble. Un arma
-- sin tipo sirve para las habilidades que no piden ninguno.
-- "Escudo" va en la mano secundaria (ArmaSecundaria): el bloqueo del Paladín.
export type TipoArma = "Daga" | "DagaDoble" | "Espada" | "Baculo" | "Arco" | "Ballesta" | "Escudo"

export type DefinicionItem = {
	Nombre: string,
	Tipo: TipoItem,
	Apilable: boolean,
	MaxStack: number?, -- solo apilables; por defecto GameConfig.Inventario.MaxStackPorDefecto
	SlotEquipo: Types.SlotEquipo?, -- solo equipos
	PrecioVenta: number, -- oro que paga un NPC
	Atributos: { Fuerza: number?, Agilidad: number?, Inteligencia: number? }?,
	-- Defensas que suma el equipo (25/12): la armadura da física y la joyería
	-- mágica. Se multiplican por la rareza, como los atributos.
	DefensaFisica: number?,
	DefensaMagica: number?,
	SoloRaidBlox: boolean?, -- ítems Únicos: solo caen de jefes RaidBlox
	Herramienta: TipoHerramienta?, -- solo Tipo "Herramienta" (se equipa en el slot Herramienta)
	TipoArma: TipoArma?, -- solo armas
	Consumo: { Recurso: "Vida" | "Mana", Porcentaje: number }?, -- solo consumibles
	Descripcion: string?,
}

local GemasConfig = require(script.Parent.GemasConfig)

local ItemCatalog: { [string]: DefinicionItem } = {
	Madera = { Nombre = "Madera", Tipo = "Material", Apilable = true, PrecioVenta = 1 },
	Piedra = { Nombre = "Piedra", Tipo = "Material", Apilable = true, PrecioVenta = 1 },
	Hierro = { Nombre = "Lingote de Hierro", Tipo = "Material", Apilable = true, PrecioVenta = 4 },
	PocionVida = {
		Nombre = "Poción de Vida",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 5,
		Consumo = { Recurso = "Vida", Porcentaje = 35 },
		Descripcion = "Recupera 35% de la vida.",
	},
	PocionMana = {
		Nombre = "Poción de Maná",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 5,
		Consumo = { Recurso = "Mana", Porcentaje = 35 },
		Descripcion = "Recupera 35% del maná.",
	},
	-- Consumibles con efecto propio (ver ConsumiblesConfig)
	PocionRegeneracion = {
		Nombre = "Poción de Regeneración",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 8,
		Descripcion = "Cura 4% de la vida cada 2 s durante 20 s.",
	},
	PocionVitalidad = {
		Nombre = "Poción de Vitalidad",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 10,
		Descripcion = "Escudo que absorbe daño por 20% de tu vida máxima durante 60 s.",
	},
	Antidoto = {
		Nombre = "Antídoto",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 8,
		Descripcion = "Quita debilitamientos, sangrados y quemaduras.",
	},
	TonicoEnergia = {
		Nombre = "Tónico de Energía",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 9,
		Descripcion = "Tónico: recupera 3% del maná o stamina cada 5 s durante 5 min.",
	},
	TonicoEnfoque = {
		Nombre = "Tónico de Enfoque",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 12,
		Descripcion = "Tónico: -10% a las recargas de habilidades durante 2 min.",
	},
	ElixirFuerza = {
		Nombre = "Elixir de Fuerza",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 18,
		Descripcion = "Elixir: +15% de ataque durante 10 min.",
	},
	ElixirAgilidad = {
		Nombre = "Elixir de Agilidad",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 18,
		Descripcion = "Elixir: -10% a las recargas de habilidades durante 10 min.",
	},
	ElixirResistencia = {
		Nombre = "Elixir de Resistencia",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 18,
		Descripcion = "Elixir: +15% de defensa durante 10 min.",
	},
	MezclaInestable = {
		Nombre = "Mezcla Inestable",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 22,
		Descripcion = "Elixir: +30% de ataque y -20% de defensa durante 5 min.",
	},
	PocionExperimental = {
		Nombre = "Poción Experimental",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 15,
		Descripcion = "Elixir de 5 min. 65%: +25% de ataque y poder. 35%: -15% de defensa.",
	},
	TeManantial = {
		Nombre = "Té de Manantial",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 7,
		Descripcion = "Infusión: recupera 2% del maná o stamina cada 5 s durante 15 min.",
	},
	TeRaices = {
		Nombre = "Té de Raíces",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 7,
		Descripcion = "Infusión: +10% de defensa durante 15 min.",
	},
	TeJazminLunar = {
		Nombre = "Té de Jazmín Lunar",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 9,
		Descripcion = "Infusión: -6% a las recargas de habilidades durante 15 min.",
	},
	AguaManantial = { Nombre = "Agua de Manantial", Tipo = "Material", Apilable = true, PrecioVenta = 1 },
	-- Comidas (Cocina): una comida activa a la vez, 20 min
	PescadoAsado = {
		Nombre = "Pescado Asado",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 6,
		Descripcion = "Comida de 20 min: +8% de defensa.",
	},
	SopaDePescado = {
		Nombre = "Sopa de Pescado",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 14,
		Descripcion = "Comida de 20 min: +10% de defensa y recupera 2% de la vida cada 5 s.",
	},
	BrochetaEspecias = {
		Nombre = "Brocheta de Especias",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 20,
		Descripcion = "Comida de 20 min: +12% de ataque.",
	},
	GuisoDelPescador = {
		Nombre = "Guiso del Pescador",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 45,
		Descripcion = "Comida de 20 min: +8% de ataque, +8% de poder y 2% de vida cada 5 s.",
	},
	TartaLunar = {
		Nombre = "Tarta Lunar",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 20,
		PrecioVenta = 60,
		Descripcion = "Comida de 20 min: +15% de poder y 4% del maná cada 5 s.",
	},
	-- Esencias (Desencantador): se usan para reforjar y engarzar
	PolvoEncantamiento = { Nombre = "Polvo de Encantamiento", Tipo = "Material", Apilable = true, PrecioVenta = 8 },
	EsenciaMagica = { Nombre = "Esencia Mágica", Tipo = "Material", Apilable = true, PrecioVenta = 25 },
	EsenciaMayor = { Nombre = "Esencia Mayor", Tipo = "Material", Apilable = true, PrecioVenta = 80 },
	FragmentoReliquia = { Nombre = "Fragmento de Reliquia", Tipo = "Material", Apilable = true, PrecioVenta = 250 },
	-- Recolección
	MineralHierro = { Nombre = "Mineral de Hierro", Tipo = "Material", Apilable = true, PrecioVenta = 2 },
	MineralPlata = { Nombre = "Mineral de Plata", Tipo = "Material", Apilable = true, PrecioVenta = 6 },
	HierbaSanadora = { Nombre = "Hierba Sanadora", Tipo = "Material", Apilable = true, PrecioVenta = 2 },
	FlorLunar = { Nombre = "Flor Lunar", Tipo = "Material", Apilable = true, PrecioVenta = 3 },
	Lino = { Nombre = "Lino", Tipo = "Material", Apilable = true, PrecioVenta = 1 },
	-- Producción
	LingotePlata = { Nombre = "Lingote de Plata", Tipo = "Material", Apilable = true, PrecioVenta = 15 },
	TelaLino = { Nombre = "Tela de Lino", Tipo = "Material", Apilable = true, PrecioVenta = 4 },
	-- Pesca (Maestro de Pesca, NPC-035)
	Trucha = { Nombre = "Trucha", Tipo = "Material", Apilable = true, PrecioVenta = 3 },
	Carpa = { Nombre = "Carpa", Tipo = "Material", Apilable = true, PrecioVenta = 2 },
	Anguila = { Nombre = "Anguila", Tipo = "Material", Apilable = true, PrecioVenta = 7 },
	SalmonPlateado = { Nombre = "Salmón Plateado", Tipo = "Material", Apilable = true, PrecioVenta = 12 },
	PezLunar = { Nombre = "Pez Lunar", Tipo = "Material", Apilable = true, PrecioVenta = 30 },
	BotaVieja = {
		Nombre = "Bota Vieja",
		Tipo = "Material",
		Apilable = true,
		PrecioVenta = 1,
		Descripcion = "Lo que el río te da cuando no es tu día.",
	},
	-- Libros de stencils (se usan una vez y desbloquean el libro entero)
	LibroRunas = {
		Nombre = "Libro de Runas",
		Tipo = "Consumible",
		Apilable = false,
		PrecioVenta = 300,
		Descripcion = "Al leerlo desbloqueás las runas para el personalizador.",
	},
	LibroHeraldica = {
		Nombre = "Libro Heráldico",
		Tipo = "Consumible",
		Apilable = false,
		PrecioVenta = 300,
		Descripcion = "Al leerlo desbloqueás los blasones para el personalizador.",
	},
	LibroBestias = {
		Nombre = "Libro de Bestias",
		Tipo = "Consumible",
		Apilable = false,
		PrecioVenta = 300,
		Descripcion = "Al leerlo desbloqueás las siluetas de bestias.",
	},
	-- Pergaminos (Inscriptor, NPC-005)
	PergaminoRegreso = {
		Nombre = "Pergamino de Regreso",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 10,
		PrecioVenta = 40,
		Descripcion = "Te devuelve a la capital de tu bando. No sirve en combate.",
	},
	PergaminoFortaleza = {
		Nombre = "Pergamino de Fortaleza",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 10,
		PrecioVenta = 70,
		Descripcion = "+10% de defensa a tu grupo cercano, 10 minutos.",
	},
	PergaminoReunion = {
		Nombre = "Pergamino de Reunión",
		Tipo = "Consumible",
		Apilable = true,
		MaxStack = 10,
		PrecioVenta = 55,
		Descripcion = "Te lleva junto al líder de tu grupo, en la misma zona.",
	},
	-- Semillas de la huerta (las vende el Arquitecto, NPC-033)
	SemillaHierba = { Nombre = "Semilla de Hierba Sanadora", Tipo = "Material", Apilable = true, PrecioVenta = 2 },
	SemillaCocina = { Nombre = "Semilla de Hierbas de Cocina", Tipo = "Material", Apilable = true, PrecioVenta = 3 },
	SemillaLunar = { Nombre = "Semilla de Flor Lunar", Tipo = "Material", Apilable = true, PrecioVenta = 3 },
	SemillaLino = { Nombre = "Semilla de Lino", Tipo = "Material", Apilable = true, PrecioVenta = 2 },
	-- Cocina (Chef, NPC-034)
	Sal = { Nombre = "Sal", Tipo = "Material", Apilable = true, PrecioVenta = 1 },
	HierbasCocina = { Nombre = "Hierbas de Cocina", Tipo = "Material", Apilable = true, PrecioVenta = 2 },
	-- Herramientas
	CanaPescar = {
		Nombre = "Caña de Pescar",
		Tipo = "Herramienta",
		Apilable = false,
		SlotEquipo = "Herramienta",
		Herramienta = "Cana",
		PrecioVenta = 8,
		Descripcion = "Equipala para pescar en las orillas.",
	},
	PicoHierro = {
		Nombre = "Pico de Hierro",
		Tipo = "Herramienta",
		Apilable = false,
		SlotEquipo = "Herramienta",
		Herramienta = "Pico",
		PrecioVenta = 8,
		Descripcion = "Equipalo para minar vetas.",
	},
	HozHierro = {
		Nombre = "Hoz de Hierro",
		Tipo = "Herramienta",
		Apilable = false,
		SlotEquipo = "Herramienta",
		Herramienta = "Hoz",
		PrecioVenta = 8,
		Descripcion = "Equipala para recolectar hierbas y lino.",
	},
	-- Equipos fabricables
	CascoHierro = {
		Nombre = "Casco de Hierro",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "Casco",
		PrecioVenta = 20,
		Atributos = { Fuerza = 3, Agilidad = 1 },
	},
	TunicaLino = {
		Nombre = "Túnica de Lino",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "Pechera",
		PrecioVenta = 18,
		Atributos = { Inteligencia = 4 },
	},
	CapaSeda = {
		Nombre = "Capa de Seda",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "Anillo1",
		PrecioVenta = 60,
		Atributos = { Agilidad = 3, Inteligencia = 3 },
	},
	AnilloPlata = {
		Nombre = "Anillo de Plata",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "Anillo1",
		PrecioVenta = 45,
		Atributos = { Fuerza = 2, Inteligencia = 3 },
	},
	-- Escudo físico de mano secundaria: el que pide la Guardia Devota del
	-- Paladín para bloquear (PaladinManager se lo da a quien no tiene ninguno;
	-- también lo vende el Herrero General).
	EscudoRoble = {
		Nombre = "Escudo de Roble",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "ArmaSecundaria",
		TipoArma = "Escudo",
		PrecioVenta = 15,
		Atributos = { Fuerza = 2 },
		Descripcion = "Escudo de madera reforzada. Permite bloquear golpes físicos.",
	},
	EspadaHierro = {
		Nombre = "Espada de Hierro",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "ArmaPrincipal",
		TipoArma = "Espada",
		PrecioVenta = 25,
		Atributos = { Fuerza = 4 },
	},
	-- Dagas: las únicas armas con las que pelea el Asesino. La de hierro la
	-- da el servidor a todo Asesino que no tenga ninguna (AsesinoManager), para
	-- que nadie quede sin poder usar sus habilidades al elegir la clase.
	DagaHierro = {
		Nombre = "Daga de Hierro",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "ArmaPrincipal",
		TipoArma = "Daga",
		PrecioVenta = 20,
		Atributos = { Fuerza = 2, Agilidad = 3 },
		Descripcion = "Hoja corta y liviana. Con ella pelea el Asesino.",
	},
	DagasGemelas = {
		Nombre = "Dagas Gemelas",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "ArmaPrincipal",
		TipoArma = "DagaDoble",
		PrecioVenta = 60,
		Atributos = { Fuerza = 3, Agilidad = 6 },
		Descripcion = "Un par de dagas balanceadas. Más críticos que fuerza.",
	},
	-- Gemas (por ahora salen de cajas; más adelante se engarzan en el equipo)
	Amatista = { Nombre = "Amatista", Tipo = "Material", Apilable = true, PrecioVenta = 20 },
	Esmeralda = { Nombre = "Esmeralda", Tipo = "Material", Apilable = true, PrecioVenta = 30 },
	Zafiro = { Nombre = "Zafiro", Tipo = "Material", Apilable = true, PrecioVenta = 35 },
	Rubi = { Nombre = "Rubí", Tipo = "Material", Apilable = true, PrecioVenta = 40 },
	Diamante = { Nombre = "Diamante", Tipo = "Material", Apilable = true, PrecioVenta = 100 },
	-- Materiales del Spoil del Chatarrero
	Chatarra = {
		Nombre = "Chatarra",
		Tipo = "Material",
		Apilable = true,
		PrecioVenta = 2,
		Descripcion = "Restos de metal. Sale del Spoil y de desmantelar equipo.",
	},
	Engranaje = {
		Nombre = "Engranaje",
		Tipo = "Material",
		Apilable = true,
		PrecioVenta = 15,
		Descripcion = "Pieza mecánica rara que el Chatarrero saca de los restos.",
	},
	NucleoTitan = {
		Nombre = "Núcleo de Titán",
		Tipo = "Material",
		Apilable = true,
		PrecioVenta = 400,
		Descripcion = "Componente legendario. Solo sale con Extracción Quirúrgica de un jefe.",
	},
	NucleoObsidiana = { Nombre = "Núcleo de Obsidiana", Tipo = "Material", Apilable = true, PrecioVenta = 30 },
	SedaArana = { Nombre = "Seda de Araña", Tipo = "Material", Apilable = true, PrecioVenta = 20 },
	PecheraCuero = {
		Nombre = "Pechera de Cuero",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "Pechera",
		PrecioVenta = 15,
		Atributos = { Fuerza = 2, Agilidad = 2 },
	},
	BaculoRoble = {
		Nombre = "Báculo de Roble",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "ArmaPrincipal",
		TipoArma = "Baculo",
		PrecioVenta = 25,
		Atributos = { Inteligencia = 5 },
	},
	AnilloCobre = {
		Nombre = "Anillo de Cobre",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "Anillo1",
		PrecioVenta = 20,
		Atributos = { Agilidad = 2, Inteligencia = 2 },
	},
	CoronaObsidiana = {
		Nombre = "Corona de Obsidiana",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "Casco",
		PrecioVenta = 500,
		Atributos = { Fuerza = 6, Agilidad = 3, Inteligencia = 6 },
		SoloRaidBlox = true,
	},
	-- Arquero (hito B, 08/12). Valores provisionales: precio, atributos y
	-- munición no los fijó el propietario. Sin modelo propio todavía: el arma
	-- es un registro del inventario, no una Tool (la Tool nunca es la fuente
	-- de verdad del arma).
	ArcoCorto = {
		Nombre = "Arco Corto",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "ArmaPrincipal",
		TipoArma = "Arco",
		PrecioVenta = 20,
		Atributos = { Agilidad = 4, Fuerza = 1 },
		Descripcion = "Arco de madera flexible. Dispara flechas; se tensa.",
	},
	BallestaLigera = {
		Nombre = "Ballesta Ligera",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "ArmaPrincipal",
		TipoArma = "Ballesta",
		PrecioVenta = 35,
		Atributos = { Agilidad = 3, Fuerza = 3 },
		Descripcion = "Dispara virotes. No se tensa: se recarga entre disparos.",
	},
	Flecha = {
		Nombre = "Flecha",
		Tipo = "Material",
		Apilable = true,
		MaxStack = 200,
		PrecioVenta = 1,
		Descripcion = "Munición de arco. Cada disparo confirmado gasta las suyas.",
	},
	Virote = {
		Nombre = "Virote",
		Tipo = "Material",
		Apilable = true,
		MaxStack = 200,
		PrecioVenta = 1,
		Descripcion = "Munición de ballesta.",
	},
	ColmilloReina = {
		Nombre = "Colmillo de la Reina",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "ArmaPrincipal",
		TipoArma = "Daga", -- confirmado por el diseñador el 07/12
		PrecioVenta = 600,
		Atributos = { Fuerza = 8, Agilidad = 6 },
		SoloRaidBlox = true,
	},
	CascoCuero = {
		Nombre = "Casco de Cuero",
		Tipo = "Equipo",
		Apilable = false,
		SlotEquipo = "Casco",
		PrecioVenta = 10,
		Atributos = { Agilidad = 1 },
	},
}

-- Las 100 gemas de Minería (en bruto y talladas) y las piezas de Joyería que se
-- hacen con ellas (GemasConfig). Las talladas que ya existían quedan como están.
for _, g in GemasConfig.Lista do
	local bruto = GemasConfig.IdBruto(g.Id)
	assert(ItemCatalog[bruto] == nil, `ItemCatalog: {bruto} ya existe`)
	ItemCatalog[bruto] = {
		Nombre = `{g.Nombre} en bruto`,
		Tipo = "Material",
		Apilable = true,
		PrecioVenta = GemasConfig.PrecioBruto(g),
		Descripcion = `Piedra de nivel {g.Nivel}. Se talla en la Mesa de Joyero.`,
	}
	if not GemasConfig.TalladasExistentes[g.Id] then
		assert(ItemCatalog[g.Id] == nil, `ItemCatalog: {g.Id} ya existe`)
		ItemCatalog[g.Id] = {
			Nombre = g.Nombre,
			Tipo = "Material",
			Apilable = true,
			PrecioVenta = GemasConfig.PrecioTallada(g),
			Descripcion = `Gema tallada de nivel {g.Nivel}. Se engarza en joyas.`,
		}
	end
	for _, tipo in GemasConfig.OrdenPiezas do
		local pieza = GemasConfig.Piezas[tipo]
		local id = GemasConfig.IdPieza(tipo, g.Id)
		assert(ItemCatalog[id] == nil, `ItemCatalog: {id} ya existe`)
		ItemCatalog[id] = {
			Nombre = `{pieza.Nombre} de {g.Nombre}`,
			Tipo = "Equipo",
			Apilable = false,
			SlotEquipo = pieza.Ranura :: any,
			PrecioVenta = GemasConfig.PrecioPieza(g, tipo),
			DefensaMagica = GemasConfig.DefensaMagica(g, tipo),
		}
	end
end

return ItemCatalog
