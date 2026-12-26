--!strict
-- HabilidadTipos: el vocabulario común de las habilidades. Tipos, efectos y la
-- tabla de calidades. Está en un módulo aparte para que ClassConfig y las
-- clases con archivo propio (Chatarrero) lo compartan sin requerirse entre sí.
--
-- Las calidades vivían en ChatarreroConfig, y la interfaz las leía de ahí
-- aunque no tienen nada de ese Chatarrero: son el nombre y el color de una
-- calidad, iguales para cualquier clase que use habilidades con calidad.

export type Stat = "Ataque" | "Poder" | "Defensa"

-- Tipo elemental de un daño (Arquero, hito D). Es aparte de la escuela
-- (Fisico/Magico, que decide defensa y esquiva): un flechazo de fuego es
-- físico y de fuego. La resistencia la pone el modelo del objetivo con el
-- atributo `Resistencia<Elemento>` (0..1; 1 = inmune). Sin elemento, igual
-- que siempre.
-- Mago Elemental (13/12): Aire, Tierra, Agua, Vida y Muerte se suman sin
-- cambiar los cuatro de siempre (el Arquero sigue igual). Vida es curación:
-- no se mitiga como daño. La resistencia se lee igual para todos, en un
-- solo lugar del motor (EfectosCombate.FactorElemental).
-- Profeta (25/12): Sagrado y Oscuridad (arma sagrada, protección divina).
export type Elemento =
	"Fuego"
	| "Hielo"
	| "Electrico"
	| "Veneno"
	| "Aire"
	| "Tierra"
	| "Agua"
	| "Vida"
	| "Muerte"
	| "Sagrado"
	| "Oscuridad"

export type Disipacion = { Nivel: number, Disipable: boolean }

export type Efecto =
	{ Tipo: "Danio", Escuela: "Fisico" | "Magico", Base: number, Escala: Stat, Factor: number, Elemento: Elemento? }
	| { Tipo: "Cura", Base: number, Factor: number }
	| { Tipo: "CuraTiempo", Base: number, Factor: number, Duracion: number, Intervalo: number }
	| {
		Tipo: "DanioTiempo",
		Escuela: "Fisico" | "Magico",
		Base: number,
		Escala: Stat,
		Factor: number,
		Duracion: number,
		Intervalo: number,
		-- Venenos tipados (opcionales): el tipo de veneno, para que otras
		-- habilidades lo encuentren (el Festín de los Mil Venenos lo detona), y
		-- cuántas dosis del mismo veneno de la misma fuente se acumulan.
		Veneno: string?,
		MaxStacks: number?,
		Elemento: Elemento?,
		Disipacion: Disipacion?,
	}
	| { Tipo: "Aturdir", Duracion: number, Elemento: Elemento? }
	-- Profeta (25/12): controles mentales. Dormir no deja actuar y se corta
	-- al recibir daño; Miedo no deja actuar. Los resiste la resistencia
	-- mental (Mental Shield).
	| { Tipo: "Dormir", Duracion: number }
	| { Tipo: "Miedo", Duracion: number }
	| { Tipo: "Provocar", Duracion: number }
	-- Porcentaje negativo = debilita (se muestra como debuff).
	| { Tipo: "Aura", Stat: Stat, Porcentaje: number, Duracion: number, Disipacion: Disipacion? }
	-- Opcionales (CombatManager.OpcionesSigilo): Vanish es una invisibilidad
	-- con nombre, que deja a los jefes con parte de su amenaza y no se detecta.
	| {
		Tipo: "Invisible",
		Duracion: number,
		Modo: string?,
		AmenazaJefe: number?,
		Indetectable: boolean?,
	}
	-- Empuja al objetivo lejos de quien lanza (solo NPCs que no sean jefes).
	| { Tipo: "Empujar", Fuerza: number }
	-- Corta el casteo del objetivo.
	| { Tipo: "Interrumpir" }
	-- Devuelve maná / stamina.
	| { Tipo: "Recurso", Cantidad: number }
	-- Escudo que absorbe daño.
	| { Tipo: "Escudo", Base: number, Duracion: number }
	-- Los golpes de quien lo tiene ignoran la defensa del objetivo.
	| { Tipo: "IgnorarArmadura", Duracion: number }
	-- Recibe `Porcentaje` % menos de daño.
	| { Tipo: "Reduccion", Porcentaje: number, Duracion: number }
	-- No puede usar habilidades (los jefes no lanzan sus ataques especiales).
	-- Opcionales: jefes a la mitad, rendimientos decrecientes en PvP
	-- (CombatManager.Silenciar). Sin ellos, la regla de siempre.
	| { Tipo: "Silenciar", Duracion: number, ReduccionJefes: boolean?, Rendimientos: boolean?, Disipacion: Disipacion? }
	-- El NPC (no jefe) deja de perseguir a quien lanza.
	| { Tipo: "PerderAgro", Duracion: number }
	-- No se puede mover (sí atacar).
	| { Tipo: "Inmovilizar", Duracion: number, Elemento: Elemento? }
	-- Camina `Porcentaje` % más lento (35 = al 65 % de su velocidad).
	| { Tipo: "Ralentizar", Porcentaje: number, Duracion: number, Disipacion: Disipacion? }
	-- Los golpes directos del cegado fallan con alta probabilidad. No son
	-- partículas: se resuelve donde se resuelven el fallo por nivel y la esquiva.
	| { Tipo: "Cegar", Duracion: number }
	-- Suma puntos porcentuales a una probabilidad (crítico o esquiva física),
	-- con los topes de ClassConfig.
	| { Tipo: "Bono", Stat: "Critico" | "Esquiva", Puntos: number, Duracion: number }
	-- Quita las ralentizaciones (no toca aturdimientos ni inmovilizaciones).
	| { Tipo: "LimpiarRalentizaciones" }
	-- Desarme (Arquero, hito E): por `Duracion` s no puede usar acciones de
	-- arma o escudo (habilidades con RequiereArma, ataques básicos, parry;
	-- en un NPC, su ataque cuerpo a cuerpo). No toca el equipo.
	| { Tipo: "Desarmar", Duracion: number }

-- A quién afecta la habilidad:
--   Enemigo / Aliado: un objetivo seleccionado (Aliado acepta al propio jugador).
--   Propio: solo quien la lanza.
--   AreaEnemigos / AreaAliados: todos en `Radio` alrededor de `Centro`.
export type TipoObjetivo = "Enemigo" | "Aliado" | "Propio" | "AreaEnemigos" | "AreaAliados"

export type Calidad = "Comun" | "Inusual" | "Rara" | "Epica" | "Legendaria"

export type Habilidad = {
	Id: string,
	Nombre: string,
	Descripcion: string,
	CostoMana: number, -- maná o stamina, según el recurso de la clase
	Cooldown: number, -- segundos
	Rango: number, -- studs hasta el objetivo (o hasta el centro del área)
	TiempoCasteo: number, -- 0 = instantánea
	Objetivo: TipoObjetivo,
	Centro: ("Objetivo" | "Propio")?, -- solo áreas
	Radio: number?, -- solo áreas y auras
	Efectos: { Efecto },
	-- Opcionales (clases con barras de habilidades, como el Chatarrero):
	Numero: number?, -- número en el catálogo de la clase
	Calidad: Calidad?,
	Categoria: number?, -- barra a la que pertenece (1..4)
	EfectosPropios: { Efecto }?, -- se aplican a quien la lanza
	Cono: number?, -- áreas centradas en uno mismo: medio ángulo (grados) hacia adelante
	ObjetivoOpcional: boolean?, -- "Enemigo" que también se puede usar sin objetivo
	Especial: string?, -- mecánica propia, registrada con CombatManager.RegistrarEspecial
	Pendiente: string?, -- sistema que falta para el efecto original (hoy usa uno parecido)
	-- Motivo por el que todavía no se puede usar. El servidor la rechaza con
	-- este texto antes de cobrar nada: es la forma honesta de tener en el
	-- catálogo una habilidad cuya mecánica no está escrita, en vez de dejarla
	-- lanzar sin hacer nada o haciendo otra cosa.
	Deshabilitada: string?,
	-- Tipos de arma con los que se puede usar (ItemCatalog.TipoArma del arma
	-- principal equipada). Sin esto, cualquier arma o ninguna.
	RequiereArma: { string }?,
	-- ¿Rompe la invisibilidad de quien la lanza? Por defecto, solo las
	-- ofensivas. Paso Sombra o UNLOCK no rompen el sigilo aunque apunten a algo.
	RompeSigilo: boolean?,
	-- Multiplicador por la espalda propio de esta habilidad. Si está, reemplaza
	-- la regla de la clase (crítico seguro): la espalda multiplica exactamente
	-- esto y el crítico se tira normal. Ejecución Sombría usa 3.
	MultiplicadorEspalda: number?,
	-- Cobro diferido: el servidor valida el recurso al lanzarla pero no cobra
	-- ni recarga hasta que la mecánica confirme el resultado
	-- (CombatManager.CobrarDiferido). UNLOCK cobra al abrir, no al intentar.
	CobroDiferido: boolean?,
	-- Ataque básico (el que alimenta el robo de vida del Sifón). Explícito: no
	-- es «cualquier habilidad de Categoría I».
	AtaqueBasico: boolean?,
	-- Las áreas no cruzan de una mazmorra a otra (CombatManager.MismaInstancia).
	MismaInstancia: boolean?,
	-- Puntos de combo que da un golpe que pega al objetivo principal, y cuántos
	-- más si fue por la espalda. Los administra la clase (AsesinoManager).
	GeneraCombo: number?,
	ComboEspalda: number?,
	-- Finalizador: consume los combos del objetivo y multiplica el daño por
	-- 1 + PorPunto * puntos, con crítico forzado.
	ConsumeCombo: { PorPunto: number }?,
	-- La mecánica necesita el punto de la mira aunque no sea un disparo
	-- (el gancho del Salto de Péndulo). Llega como `apunte` a Puede/Hacer.
	UsaApunte: boolean?,
	-- Referencia del documento maestro de la clase (p. ej. "ARCHER_004").
	Ref: string?,
	-- Recarga exacta: ni la prisa ni los talentos de recarga la acortan
	-- (Arquero, categorías II–IV: 120/600/1200 s exactos).
	RecargaExacta: boolean?,
	-- Disparo balístico del servidor (ProyectilesManager): el impacto no se
	-- resuelve al lanzar, sino cuando el proyectil simulado toca algo.
	Balistica: Balistica?,
	-- Zona de daño en el tiempo (ZonasCombate): no aplica nada al lanzar; los
	-- efectos van en cada pulso a los enemigos de la zona, como mucho
	-- `MaxImpactos` veces a cada uno. `Municion`: costo por activación (no por
	-- flecha visual). La Lluvia de Flechas.
	Zona: {
		Duracion: number,
		Intervalo: number,
		MaxImpactos: number,
		Municion: number?,
		-- Presupuesto por pulso: como mucho tantos enemigos (los más cercanos al
		-- centro). Sin esto, todos los de la zona.
		MaxObjetivos: number?,
	}?,
	-- La mecánica propia resuelve a quién afecta (Ráfaga de Mil Soles: cono con
	-- línea de visión y altura): el motor no aplica `Efectos` al lanzar.
	ResuelveEspecial: boolean?,
	ObjetivoAliadoEstricto: boolean?,
	SeleccionCaido: boolean?,
	RevalidarEspecial: boolean?,
	-- Arcanista (22/12): el objetivo puede ser CUALQUIER combatiente vivo
	-- seleccionado (también un enemigo o un Neutral) o uno mismo sin
	-- selección; el motor valida vida, alcance, línea de visión e instancia y
	-- la mecánica decide el resto. Ninguna regla de bando lo frena: no es
	-- ofensiva.
	ObjetivoCualquiera: boolean?,
	-- El objetivo lo valida SOLO la mecánica (la transferencia de maná, que
	-- tiene que poner la recarga aun cuando falla por rango o vida).
	ObjetivoLibre: boolean?,
	-- Summoner (docs/summoner.md): quién la lanza. "Invocacion" = la entidad
	-- activa (fuente del daño), con la recarga del jugador. Sin el campo, el
	-- jugador, como en todas las clases.
	Dueno: "Invocacion"?,
	-- Arquetipo al que pertenece una habilidad de invocación
	-- ("PHYSICAL" | "MAGICAL" | "BUFFER" | "DEBUFFER").
	Arquetipo: string?,
	-- Las invocaciones del Summoner: qué arquetipo invoca. Van en el selector,
	-- fuera de las cuatro barras (`Selector`).
	Invoca: string?,
	Selector: boolean?,
	-- Mago Elemental: elemento al que pertenece ("FIRE", "AIR", ...). El
	-- servidor solo la deja lanzar si coincide con el elemento consagrado
	-- del jugador (ReglasElementales.Autoriza), antes de cobrar nada.
	ElementId: string?,
	-- Tiempo de casteo FIJO (canal de la Meditación de Maná del Archimago):
	-- ninguna velocidad de casteo ni casteo instantáneo lo acorta.
	CasteoFijo: boolean?,
}

-- Parámetros de un disparo balístico. El perfil del arma (ArqueroConfig.
-- Balance.Perfiles) da velocidad, gravedad y alcances; esto los modifica.
export type Balistica = {
	Municion: number, -- unidades de munición que consume al confirmarse
	Proyectiles: number?, -- flechas por disparo (abanico); 1 por defecto
	Abanico: number?, -- apertura total del abanico en grados
	Penetracion: number?, -- enemigos extra que atraviesa (0 por defecto)
	FactorVelocidad: number?,
	FactorGravedad: number?,
	Empuje: number?, -- studs que empuja al impactar
	Rafaga: { Cantidad: number, Intervalo: number }?,
	Guiado: { Giro: number, Adquisicion: number }?, -- grados/s; studs
	-- Tensión del arco: Minima (s) para poder soltar, Requerida (s) para la
	-- carga completa. Sin esto, dispara al instante con carga completa.
	Tension: { Minima: number, Requerida: number }?,
	-- ¿Se puede tensar o disparar caminando?
	MovilEnTension: boolean,
	-- Al tocar una superficie o un enemigo, explota: los efectos de la
	-- habilidad se aplican a los enemigos en `Radio` con línea de visión desde
	-- la explosión (no al impactado directo por separado).
	Explosion: { Radio: number }?,
	-- Atraviesa las piezas del mapa marcadas con el atributo
	-- `AtravesablePorFlechas = true` (y solo esas: nunca paredes, puertas ni
	-- límites de encuentro, que no se marcan). El Railgun.
	Atravesar: boolean?,
	-- Al impactar, la electricidad salta a otros enemigos: hasta `Total`
	-- enemigos distintos contando el primero, a no más de `Radio` del último
	-- y con línea de visión. La Flecha Eléctrica.
	Cadena: { Total: number, Radio: number }?,
	-- Solo se puede disparar a un jefe (Baliza de Marcaje).
	SoloJefes: boolean?,
	-- Al impactar a un jefe, lo marca `Duracion` s: los del grupo del tirador
	-- le hacen `Bono` más de daño (una marca por jefe; no se acumulan).
	Marca: { Duracion: number, Bono: number }?,
	-- Ejecución (Juicio Celestial): al impactar, si el objetivo es de ese
	-- rango y le queda `Umbral` de vida o menos, muere por la tubería normal.
	Ejecucion: { Rango: string, Umbral: number }?,
}

return {
	Calidades = {
		Comun = { Nombre = "Común", Color = Color3.fromRGB(200, 200, 205) },
		Inusual = { Nombre = "Inusual", Color = Color3.fromRGB(90, 210, 110) },
		Rara = { Nombre = "Rara", Color = Color3.fromRGB(80, 150, 255) },
		Epica = { Nombre = "Épica", Color = Color3.fromRGB(180, 90, 255) },
		Legendaria = { Nombre = "Legendaria", Color = Color3.fromRGB(255, 170, 40) },
	} :: { [string]: { Nombre: string, Color: Color3 } },
}
