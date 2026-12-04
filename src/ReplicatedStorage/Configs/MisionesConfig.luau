--!strict
-- MisionesConfig: NPCs que dan misiones y las misiones. Lo leen el servidor
-- (reglas) y el cliente (diálogos, marcadores y seguimiento).
--
-- Objetivos:
--   Matar      Objetivo = id del enemigo (EnemigosConfig.Enemigos o RaidBloxConfig.Jefes).
--              Cuenta para todos los que participaron en la pelea.
--   Recolectar Objetivo = id del ítem. Se cuenta lo que tenés en la mochila y
--              se entrega (se quita) al completar la misión.
--   Hablar     Objetivo = id del NPC. Se cumple al hablarle.
--   Rival      Objetivo = "" (cualquiera). Se cumple derrotando jugadores del
--              bando rival; solo lo usan los contratos de PvP del Tablón.

export type TipoObjetivo = "Matar" | "Recolectar" | "Hablar" | "Rival"
export type Objetivo = { Id: string, Tipo: TipoObjetivo, Objetivo: string, Cantidad: number, Texto: string }
export type RecompensaItem = { ItemId: string, Cantidad: number, Rareza: string? }
export type Mision = {
	Nombre: string,
	Descripcion: string,
	NivelRequerido: number,
	Npc: string, -- quien la da
	NpcEntrega: string?, -- quien la recibe (por defecto, el mismo)
	Previa: string?, -- misión que hay que haber completado antes
	Repetible: boolean?,
	-- Misión diaria del Tablón: se puede tomar una vez por día y hay un tope
	-- de cuántas por día (ProgresionSocialConfig.Diarias).
	Diaria: boolean?,
	-- Contrato semanal: una vez por semana, con su propio cupo y mucho mejor
	-- pago (ProgresionSocialConfig.Semanales).
	Semanal: boolean?,
	-- Contrato de PvP: necesita bando (un Violeta no tiene rivales).
	Pvp: boolean?,
	Objetivos: { Objetivo },
	Recompensas: { Xp: number, Oro: number, Items: { RecompensaItem }? },
}
export type Npc = { Nombre: string, Titulo: string, Color: Color3, Posicion: Vector3 }

local MisionesConfig = {
	MaxActivas = 10,
	DistanciaNpc = 14,

	-- NPCs de la zona de pruebas (en los mapas reales, una parte con la
	-- etiqueta "NpcMision" y el atributo NpcId en el modelo).
	Npcs = {
		Capitan = {
			Nombre = "Capitán Aldric",
			Titulo = "Guardia del reino",
			Color = Color3.fromRGB(70, 90, 160),
			Posicion = Vector3.new(-12, 0, -22),
		},
		Herrero = {
			Nombre = "Brom",
			Titulo = "Herrero",
			Color = Color3.fromRGB(120, 70, 40),
			Posicion = Vector3.new(64, 0, -32),
		},
		Herbolaria = {
			Nombre = "Mira",
			Titulo = "Herbolaria",
			Color = Color3.fromRGB(70, 140, 70),
			Posicion = Vector3.new(92, 0, -50),
		},
		Tablon = {
			Nombre = "Tablón de Anuncios",
			Titulo = "Contratos del día",
			Color = Color3.fromRGB(120, 85, 55),
			Posicion = Vector3.new(-20, 0, 2),
		},
	} :: { [string]: Npc },

	Misiones = {
		-- Diarias del Tablón: repetibles, una vez por día cada una.
		DiariaCazaLobos = {
			Nombre = "Contrato: manada de lobos",
			Descripcion = "El tablón pide reducir la manada de lobos que ronda el camino.",
			NivelRequerido = 1,
			Npc = "Tablon",
			Repetible = true,
			Diaria = true,
			Objetivos = { { Id = "l", Tipo = "Matar", Objetivo = "Lobo", Cantidad = 8, Texto = "Derrotá lobos" } },
			Recompensas = { Xp = 60, Oro = 25 },
		},
		DiariaMineral = {
			Nombre = "Contrato: mineral de hierro",
			Descripcion = "La fragua necesita mineral y paga por él.",
			NivelRequerido = 1,
			Npc = "Tablon",
			Repetible = true,
			Diaria = true,
			Objetivos = {
				{
					Id = "m",
					Tipo = "Recolectar",
					Objetivo = "MineralHierro",
					Cantidad = 10,
					Texto = "Entregá mineral de hierro",
				},
			},
			Recompensas = { Xp = 50, Oro = 30 },
		},
		DiariaHierbas = {
			Nombre = "Contrato: hierbas sanadoras",
			Descripcion = "El boticario se quedó sin existencias.",
			NivelRequerido = 1,
			Npc = "Tablon",
			Repetible = true,
			Diaria = true,
			Objetivos = {
				{
					Id = "h",
					Tipo = "Recolectar",
					Objetivo = "HierbaSanadora",
					Cantidad = 8,
					Texto = "Entregá hierbas sanadoras",
				},
			},
			Recompensas = { Xp = 50, Oro = 25 },
		},
		DiariaPractica = {
			Nombre = "Contrato: entrenamiento diario",
			Descripcion = "Mantené la forma con los muñecos de práctica.",
			NivelRequerido = 1,
			Npc = "Tablon",
			Repetible = true,
			Diaria = true,
			Objetivos = {
				{ Id = "p", Tipo = "Matar", Objetivo = "Muneco", Cantidad = 10, Texto = "Derrotá muñecos" },
			},
			Recompensas = { Xp = 40, Oro = 20 },
		},
		DiariaBandidos = {
			Nombre = "Contrato: bandidos del camino",
			Descripcion = "Los bandidos asaltan a los mercaderes. Pagan por cada uno.",
			NivelRequerido = 3,
			Npc = "Tablon",
			Repetible = true,
			Diaria = true,
			Objetivos = {
				{ Id = "b", Tipo = "Matar", Objetivo = "Bandido", Cantidad = 6, Texto = "Derrotá bandidos" },
			},
			Recompensas = { Xp = 80, Oro = 40 },
		},
		-- Contratos de PvP: solo para quien tiene bando. Cuentan derrotas de
		-- jugadores del bando rival, con tope diario y espera por víctima
		-- (ProgresionSocialConfig.Pvp), para que no se arreglen entre amigos.
		PvpEscaramuza = {
			Nombre = "Contrato de guerra: escaramuza",
			Descripcion = "El tablón paga por cada enemigo del bando rival que caiga.",
			NivelRequerido = 5,
			Npc = "Tablon",
			Repetible = true,
			Diaria = true,
			Pvp = true,
			Objetivos = {
				{ Id = "r", Tipo = "Rival", Objetivo = "", Cantidad = 3, Texto = "Derrotá enemigos del bando rival" },
			},
			Recompensas = { Xp = 90, Oro = 45 },
		},
		PvpOfensiva = {
			Nombre = "Contrato de guerra: ofensiva",
			Descripcion = "Una semana de presión sobre el bando rival, bien paga.",
			NivelRequerido = 8,
			Npc = "Tablon",
			Repetible = true,
			Semanal = true,
			Pvp = true,
			Objetivos = {
				{ Id = "r", Tipo = "Rival", Objetivo = "", Cantidad = 15, Texto = "Derrotá enemigos del bando rival" },
			},
			Recompensas = { Xp = 150, Oro = 70 },
		},
		-- Contratos semanales: pocos, largos y mucho mejor pagos.
		SemanalCazaMayor = {
			Nombre = "Contrato semanal: caza mayor",
			Descripcion = "El tablón junta encargos de toda la semana: hay que limpiar el camino.",
			NivelRequerido = 5,
			Npc = "Tablon",
			Repetible = true,
			Semanal = true,
			Objetivos = {
				{ Id = "l", Tipo = "Matar", Objetivo = "Lobo", Cantidad = 25, Texto = "Derrotá lobos" },
				{ Id = "b", Tipo = "Matar", Objetivo = "Bandido", Cantidad = 15, Texto = "Derrotá bandidos" },
			},
			Recompensas = { Xp = 120, Oro = 60 },
		},
		SemanalAbastecimiento = {
			Nombre = "Contrato semanal: abastecimiento",
			Descripcion = "La fragua y el boticario hacen pedido grande para la semana.",
			NivelRequerido = 3,
			Npc = "Tablon",
			Repetible = true,
			Semanal = true,
			Objetivos = {
				{
					Id = "m",
					Tipo = "Recolectar",
					Objetivo = "MineralHierro",
					Cantidad = 40,
					Texto = "Entregá mineral de hierro",
				},
				{
					Id = "h",
					Tipo = "Recolectar",
					Objetivo = "HierbaSanadora",
					Cantidad = 30,
					Texto = "Entregá hierbas sanadoras",
				},
			},
			Recompensas = { Xp = 100, Oro = 55 },
		},
		Bienvenida = {
			Nombre = "Bienvenida al reino",
			Descripcion = "El capitán quiere que conozcas a Brom, el herrero, junto a las estaciones de crafteo.",
			NivelRequerido = 1,
			Npc = "Capitan",
			NpcEntrega = "Herrero",
			Objetivos = { { Id = "h", Tipo = "Hablar", Objetivo = "Herrero", Cantidad = 1, Texto = "Hablá con Brom" } },
			Recompensas = { Xp = 50, Oro = 20 },
		},
		PracticaCombate = {
			Nombre = "Práctica de combate",
			Descripcion = "Afiná tus golpes con los muñecos de práctica.",
			NivelRequerido = 1,
			Npc = "Capitan",
			Repetible = true,
			Objetivos = { { Id = "m", Tipo = "Matar", Objetivo = "Muneco", Cantidad = 5, Texto = "Derrotá muñecos" } },
			Recompensas = { Xp = 40, Oro = 10 },
		},
		LobosAlAcecho = {
			Nombre = "Lobos al acecho",
			Descripcion = "Los lobos grises atacan a los viajeros. Reducí la manada.",
			NivelRequerido = 1,
			Npc = "Capitan",
			Previa = "Bienvenida",
			Objetivos = { { Id = "m", Tipo = "Matar", Objetivo = "Lobo", Cantidad = 3, Texto = "Lobos grises" } },
			Recompensas = { Xp = 150, Oro = 40, Items = { { ItemId = "PocionVida", Cantidad = 2 } } },
		},
		BandidosDelCamino = {
			Nombre = "Bandidos del camino",
			Descripcion = "Un grupo de bandidos asalta el camino del reino.",
			NivelRequerido = 3,
			Npc = "Capitan",
			Previa = "LobosAlAcecho",
			Objetivos = { { Id = "m", Tipo = "Matar", Objetivo = "Bandido", Cantidad = 2, Texto = "Bandidos" } },
			Recompensas = { Xp = 300, Oro = 80, Items = { { ItemId = "AnilloCobre", Cantidad = 1, Rareza = "Raro" } } },
		},
		HierbasCurativas = {
			Nombre = "Hierbas curativas",
			Descripcion = "Mira necesita hierbas sanadoras para sus pociones.",
			NivelRequerido = 1,
			Npc = "Herbolaria",
			Objetivos = {
				{ Id = "r", Tipo = "Recolectar", Objetivo = "HierbaSanadora", Cantidad = 5, Texto = "Hierba Sanadora" },
			},
			Recompensas = { Xp = 120, Oro = 30, Items = { { ItemId = "PocionVida", Cantidad = 3 } } },
		},
		MineralParaLaForja = {
			Nombre = "Mineral para la forja",
			Descripcion = "Brom se quedó sin mineral de hierro.",
			NivelRequerido = 1,
			Npc = "Herrero",
			Objetivos = {
				{
					Id = "r",
					Tipo = "Recolectar",
					Objetivo = "MineralHierro",
					Cantidad = 6,
					Texto = "Mineral de Hierro",
				},
			},
			Recompensas = { Xp = 150, Oro = 50, Items = { { ItemId = "Hierro", Cantidad = 2 } } },
		},
		ElGolem = {
			Nombre = "El Gólem de Obsidiana",
			Descripcion = "Un gólem antiguo despertó al sur. Reuní un grupo y derrotalo.",
			NivelRequerido = 5,
			Npc = "Capitan",
			Previa = "BandidosDelCamino",
			Objetivos = {
				{ Id = "m", Tipo = "Matar", Objetivo = "GolemObsidiana", Cantidad = 1, Texto = "Gólem de Obsidiana" },
			},
			Recompensas = { Xp = 1500, Oro = 500 },
		},
	} :: { [string]: Mision },
}

return MisionesConfig
