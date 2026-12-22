--!strict
-- ArcanistaConfig: la decimoquinta clase (orden maestra del 22/12).
-- Soporte arcano de maná: transferencia instantánea individual, curación
-- secundaria, tres ataques individuales con proyectil y control de un
-- objetivo. Sin resurrección, sin áreas, sin robo de maná propio.
--
-- Decisiones FIRMES del dueño (no se tocan para pasar una prueba): rango 40,
-- transferencia (1 maná por nivel, 120 % / 80 % / Arcanista 120 % siempre,
-- recarga 3 s), ralentización −20 % 5 s (recarga 15 s), inmovilización 2 s
-- (recarga 10 s), interrupción (recarga 20 s, bloqueo 1 s), cura directa 20 %
-- del Sanador comparable (recarga 5 s), HoT 25 % en dos pulsos (t = 2 y 6 s,
-- recarga 20 s), Sobrecarga 15 s, Energía 90 s a pie.
-- PROVISIONAL (balance ajustable, no decidido por el dueño): todo lo marcado
-- «provisional» en `Balance` y los costos de maná de cada habilidad.

local Tipos = require(script.Parent.HabilidadTipos)

local CLASE = "Arcanista"

local Balance = {
	Rango = 40,
	Transferencia = {
		Recarga = 3, -- firme
		PuntosPorNivel = 1, -- firme
	},
	-- Energía Arcana (firme: 90 s a pie, ~60 s combinada, decae solo fuera de
	-- combate e inactivo). El resto, provisional.
	Energia = {
		SegundosCaminando = 90,
		-- Supuesto implementativo PROVISIONAL (aclaración 4 sin respuesta,
		-- criterio A): +3 % por control logrado, limpieza real o mitigación
		-- puesta; nunca por curas, ataques, transferencias ni daño recibido.
		PorAccion = 3,
		MaxAccionesPorSegundo = 2,
		GraciaInactividad = 10, -- provisional
		DecaimientoPorSegundo = 2, -- provisional
		VelocidadMinima = 4, -- studs/s
		FactorVelocidadMax = 1.4,
		SaltoMaximo = 12, -- studs por muestra (0,25 s): más es un teletransporte
		Muestreo = 0.25,
	},
	Sobrecarga = { Duracion = 15 }, -- firme
	Control = {
		Lentitud = { Porcentaje = 20, Duracion = 5 }, -- firme
		Raiz = { Duracion = 2 }, -- firme
		BloqueoCasteo = 1, -- firme
		-- Variantes superiores (provisional).
		LentitudSuperior = { Porcentaje = 35, Duracion = 8 },
		RaizSuperior = { Duracion = 4 },
		Sello = { Porcentaje = 30, Duracion = 6, Raiz = 2 },
		Condena = { Porcentaje = 40, Duracion = 10, Raiz = 3 },
	},
	Cura = {
		-- 20 % de «Sanar» del Sanador (Base 25, Factor 1,4 de Poder): firme el
		-- 20 %; los números salen de esa ficha.
		FraccionSanador = 0.2,
		BaseSanador = 25,
		FactorSanador = 1.4,
		HoTFraccion = 0.25, -- firme
		HoTPulsos = { 2, 6 }, -- firme: segundos desde la aplicación
	},
	-- Daño: ~25 % de un DPS mágico comparable (el Proyectil Arcano del Mago,
	-- Base 10 / Factor 0,9 cada 1,5 s). Provisional y a medir en Studio.
	Proyectil = { Velocidad = 70, Radio = 0.7, Vida = 1.2 },
	Drenaje = { FraccionMax = 0.15 }, -- provisional: 15 % del maná máximo
	Mitigacion = {
		Velo = { Factor = 0.8, Duracion = 8 },
		Guarda = { Factor = 0.75, Duracion = 8 },
		Amparo = { Factor = 0.6, Duracion = 10 },
		Resguardo = { Factor = 0.5, Duracion = 6 },
		Manto = { Factor = 0.4, Duracion = 8 },
		Refugio = { Factor = 0.5, Duracion = 8 },
	},
	Ahorro = { Factor = 0.8, Duracion = 15 }, -- −20 % costo de hechizos
	Eficiencia = { Factor = 0.65, Duracion = 20 }, -- −35 %
	PasoLigero = { Factor = 1.25, Duracion = 6 },
	CaminoAcelerado = { Factor = 1.5, Duracion = 8 },
	Claridad = { Factor = 1.3, Duracion = 12 }, -- velocidad de casteo propia
	Trascendencia = { Duracion = 20, Casteo = 1.25, Recibido = 0.85, Infligido = 1.2 },
}

type Entrada = {
	Id: string,
	Nombre: string,
	Descripcion: string,
	Objetivo: Tipos.TipoObjetivo,
	Costo: number,
	Recarga: number,
	Casteo: number?,
	Rango: number?,
	Especial: string,
	Cualquiera: boolean?, -- cualquier jugador (también enemigos), el motor valida
	Libre: boolean?, -- el objetivo lo valida la mecánica (la transferencia)
	Danio: { Base: number, Factor: number }?,
}

local R = Balance.Rango
local entradas: { Entrada } = {
	-- I · 8 (2–3 s salvo las excepciones firmes)
	{
		Id = "ARC_001",
		Nombre = "Transferencia de Maná",
		Descripcion = "Le pasa al objetivo seleccionado 1 de maná por nivel, al instante. Cuesta 120 % de lo entregado (80 % en Sobrecarga; a otro Arcanista, siempre 120 %).",
		Objetivo = "Propio",
		Costo = 0,
		Recarga = Balance.Transferencia.Recarga,
		Especial = "ARC_Transferir",
		Libre = true,
	},
	{
		Id = "ARC_002",
		Nombre = "Proyectil de Afinidad",
		Descripcion = "Proyectil visible y esquivable con el elemento de tu afinidad.",
		Objetivo = "Enemigo",
		Costo = 4,
		Recarga = 2.5,
		Especial = "ARC_Proyectil",
		Danio = { Base = 4, Factor = 0.38 },
	},
	{
		Id = "ARC_003",
		Nombre = "Curación Arcana",
		Descripcion = "Cura a vos o a cualquier jugador (20 % de una cura del Sanador).",
		Objetivo = "Propio",
		Costo = 8,
		Recarga = 5,
		Casteo = 1,
		Especial = "ARC_Cura",
		Cualquiera = true,
	},
	{
		Id = "ARC_004",
		Nombre = "Reparación Persistente",
		Descripcion = "Cura el 25 % de tu Curación Arcana en dos pulsos, a los 2 s y a los 6 s. También a invocaciones.",
		Objetivo = "Propio",
		Costo = 10,
		Recarga = 20,
		Especial = "ARC_HoT",
		Cualquiera = true,
	},
	{
		Id = "ARC_005",
		Nombre = "Bruma Lenta",
		Descripcion = "−20 % de velocidad de movimiento durante 5 s. Volver a lanzarla renueva el tiempo.",
		Objetivo = "Enemigo",
		Costo = 6,
		Recarga = 15,
		Especial = "ARC_Lentitud",
	},
	{
		Id = "ARC_006",
		Nombre = "Grillete Arcano",
		Descripcion = "Inmoviliza 2 s sin silenciar. Si ya estaba inmovilizado, queda el tiempo mayor.",
		Objetivo = "Enemigo",
		Costo = 8,
		Recarga = 10,
		Especial = "ARC_Raiz",
	},
	{
		Id = "ARC_007",
		Nombre = "Corte de Conjuro",
		Descripcion = "Corta un hechizo con tiempo de lanzamiento: el hechizo queda en recarga completa y no puede empezar otro por 1 s.",
		Objetivo = "Enemigo",
		Costo = 6,
		Recarga = 20,
		Especial = "ARC_Interrumpir",
	},
	{
		Id = "ARC_008",
		Nombre = "Activar Sobrecarga Arcana",
		Descripcion = "Con la Energía Arcana al 100 %: 15 s en los que transferir a quien no es Arcanista cuesta 80 %.",
		Objetivo = "Propio",
		Costo = 0,
		Recarga = 0,
		Especial = "ARC_Sobrecarga",
	},
	-- II · 8 (120 s exactos)
	{
		Id = "ARC_009",
		Nombre = "Lanza de Afinidad",
		Descripcion = "Proyectil mayor con el elemento de tu afinidad.",
		Objetivo = "Enemigo",
		Costo = 18,
		Recarga = 120,
		Casteo = 1,
		Especial = "ARC_Proyectil",
		Danio = { Base = 14, Factor = 0.8 },
	},
	{
		Id = "ARC_010",
		Nombre = "Drenaje de Reserva",
		Descripcion = "Destruye hasta el 15 % del maná máximo del enemigo. No te devuelve nada.",
		Objetivo = "Enemigo",
		Costo = 14,
		Recarga = 120,
		Especial = "ARC_Drenaje",
	},
	{
		Id = "ARC_011",
		Nombre = "Purificación Arcana",
		Descripcion = "Quita un debilitamiento leve tuyo o de otro jugador.",
		Objetivo = "Propio",
		Costo = 10,
		Recarga = 120,
		Especial = "ARC_Purificar",
		Cualquiera = true,
	},
	{
		Id = "ARC_012",
		Nombre = "Velo de Mitigación",
		Descripcion = "−20 % de daño recibido durante 8 s (sobre vos).",
		Objetivo = "Propio",
		Costo = 12,
		Recarga = 120,
		Especial = "ARC_Mitigar",
	},
	{
		Id = "ARC_013",
		Nombre = "Ahorro de Conjuros",
		Descripcion = "Un aliado gasta 20 % menos maná en sus hechizos durante 15 s.",
		Objetivo = "Aliado",
		Costo = 15,
		Recarga = 120,
		Especial = "ARC_Ahorro",
	},
	{
		Id = "ARC_014",
		Nombre = "Paso Ligero",
		Descripcion = "+25 % de velocidad de movimiento durante 6 s.",
		Objetivo = "Propio",
		Costo = 10,
		Recarga = 120,
		Especial = "ARC_Velocidad",
	},
	{
		Id = "ARC_015",
		Nombre = "Claridad del Lanzador",
		Descripcion = "+30 % de velocidad de lanzamiento durante 12 s (solo vos).",
		Objetivo = "Propio",
		Costo = 12,
		Recarga = 120,
		Especial = "ARC_Claridad",
	},
	{
		Id = "ARC_016",
		Nombre = "Guarda Arcana",
		Descripcion = "−25 % de daño recibido durante 8 s a un jugador.",
		Objetivo = "Propio",
		Costo = 14,
		Recarga = 120,
		Especial = "ARC_Mitigar",
		Cualquiera = true,
	},
	-- III · 8 (600 s exactos)
	{
		Id = "ARC_017",
		Nombre = "Saeta de Afinidad Superior",
		Descripcion = "Tu ataque más fuerte: un proyectil con el elemento de tu afinidad.",
		Objetivo = "Enemigo",
		Costo = 30,
		Recarga = 600,
		Casteo = 1.5,
		Especial = "ARC_Proyectil",
		Danio = { Base = 25, Factor = 1.4 },
	},
	{
		Id = "ARC_018",
		Nombre = "Sigilo del Andar Inerte",
		Descripcion = "−35 % de velocidad durante 8 s. No se suma con la Bruma: queda la más fuerte.",
		Objetivo = "Enemigo",
		Costo = 18,
		Recarga = 600,
		Especial = "ARC_Lentitud",
	},
	{
		Id = "ARC_019",
		Nombre = "Ruptura de Ritual",
		Descripcion = "Corta un hechizo en lanzamiento a 55 studs aunque el objetivo resista interrupciones.",
		Objetivo = "Enemigo",
		Costo = 16,
		Recarga = 600,
		Rango = 55,
		Especial = "ARC_Interrumpir",
	},
	{
		Id = "ARC_020",
		Nombre = "Prisión de Convergencia",
		Descripcion = "Inmoviliza 4 s. Si ya estaba inmovilizado, queda el tiempo mayor.",
		Objetivo = "Enemigo",
		Costo = 20,
		Recarga = 600,
		Especial = "ARC_Raiz",
	},
	{
		Id = "ARC_021",
		Nombre = "Amparo Profundo",
		Descripcion = "−40 % de daño recibido durante 10 s a un jugador.",
		Objetivo = "Propio",
		Costo = 22,
		Recarga = 600,
		Especial = "ARC_Mitigar",
		Cualquiera = true,
	},
	{
		Id = "ARC_022",
		Nombre = "Resguardo del Viajero",
		Descripcion = "−50 % de daño recibido durante 6 s (sobre vos).",
		Objetivo = "Propio",
		Costo = 20,
		Recarga = 600,
		Especial = "ARC_Mitigar",
	},
	{
		Id = "ARC_023",
		Nombre = "Limpieza Selectiva",
		Descripcion = "Quita un debilitamiento leve o moderado tuyo o de otro jugador.",
		Objetivo = "Propio",
		Costo = 18,
		Recarga = 600,
		Especial = "ARC_Purificar",
		Cualquiera = true,
	},
	{
		Id = "ARC_024",
		Nombre = "Sello de Desvío",
		Descripcion = "−30 % de velocidad 6 s, inmoviliza 2 s y corta el hechizo en curso, si lo hay.",
		Objetivo = "Enemigo",
		Costo = 24,
		Recarga = 600,
		Especial = "ARC_Combinado",
	},
	-- IV · 6 (1200 s exactos)
	{
		Id = "ARC_025",
		Nombre = "Trascendencia Arcana",
		Descripcion = "20 s: +25 % de velocidad de lanzamiento, −15 % de daño recibido y +20 % de daño propio.",
		Objetivo = "Propio",
		Costo = 35,
		Recarga = 1200,
		Especial = "ARC_Trascendencia",
	},
	{
		Id = "ARC_026",
		Nombre = "Manto de Resistencia",
		Descripcion = "−60 % de daño recibido durante 8 s (sobre vos).",
		Objetivo = "Propio",
		Costo = 30,
		Recarga = 1200,
		Especial = "ARC_Mitigar",
	},
	{
		Id = "ARC_027",
		Nombre = "Bendición de Eficiencia",
		Descripcion = "Un aliado gasta 35 % menos maná en sus hechizos durante 20 s.",
		Objetivo = "Aliado",
		Costo = 30,
		Recarga = 1200,
		Especial = "ARC_Ahorro",
	},
	{
		Id = "ARC_028",
		Nombre = "Camino Acelerado",
		Descripcion = "+50 % de velocidad de movimiento durante 8 s.",
		Objetivo = "Propio",
		Costo = 25,
		Recarga = 1200,
		Especial = "ARC_Velocidad",
	},
	{
		Id = "ARC_029",
		Nombre = "Refugio Individual",
		Descripcion = "−50 % de daño recibido durante 8 s a un jugador.",
		Objetivo = "Propio",
		Costo = 30,
		Recarga = 1200,
		Especial = "ARC_Mitigar",
		Cualquiera = true,
	},
	{
		Id = "ARC_030",
		Nombre = "Condena de Quietud",
		Descripcion = "−40 % de velocidad 10 s, inmoviliza 3 s y corta el hechizo en curso. No afecta jefes.",
		Objetivo = "Enemigo",
		Costo = 40,
		Recarga = 1200,
		Especial = "ARC_Combinado",
	},
}

local categorias = {
	{ Nombre = "I · Maná y control", Recarga = "2-20 s" },
	{ Nombre = "II · Apoyo y defensa", Recarga = "2 min" },
	{ Nombre = "III · Control superior", Recarga = "10 min" },
	{ Nombre = "IV · Trascendencia", Recarga = "20 min" },
}

-- Parámetros de cada habilidad para el servidor (por Id).
local Parametros: { [string]: { [string]: any } } = {
	ARC_005 = Balance.Control.Lentitud,
	ARC_018 = Balance.Control.LentitudSuperior,
	ARC_006 = Balance.Control.Raiz,
	ARC_020 = Balance.Control.RaizSuperior,
	ARC_007 = { IgnoraResistencia = false },
	ARC_019 = { IgnoraResistencia = true },
	ARC_024 = Balance.Control.Sello,
	ARC_030 = Balance.Control.Condena,
	ARC_011 = { Nivel = 1 },
	ARC_023 = { Nivel = 2 },
	ARC_012 = Balance.Mitigacion.Velo,
	ARC_016 = Balance.Mitigacion.Guarda,
	ARC_021 = Balance.Mitigacion.Amparo,
	ARC_022 = Balance.Mitigacion.Resguardo,
	ARC_026 = Balance.Mitigacion.Manto,
	ARC_029 = Balance.Mitigacion.Refugio,
	ARC_013 = Balance.Ahorro,
	ARC_027 = Balance.Eficiencia,
	ARC_014 = Balance.PasoLigero,
	ARC_028 = Balance.CaminoAcelerado,
}

local habilidades: { Tipos.Habilidad } = {}
local danios: { [string]: { Base: number, Factor: number } } = {}
for i, e in entradas do
	local cat = if i <= 8 then 1 elseif i <= 16 then 2 elseif i <= 24 then 3 else 4
	habilidades[i] = {
		Id = e.Id,
		Ref = e.Id,
		Numero = i,
		Nombre = e.Nombre,
		Descripcion = e.Descripcion,
		Categoria = cat,
		CostoMana = e.Costo,
		Cooldown = e.Recarga,
		RecargaExacta = cat > 1,
		Rango = if e.Objetivo == "Propio" and not e.Cualquiera and not e.Libre then 0 else (e.Rango or R),
		TiempoCasteo = e.Casteo or 0,
		Objetivo = e.Objetivo,
		Efectos = {},
		Especial = e.Especial,
		ResuelveEspecial = true,
		ObjetivoCualquiera = e.Cualquiera,
		ObjetivoLibre = e.Libre,
		CobroDiferido = e.Libre,
		MismaInstancia = true,
	}
	if e.Danio then
		danios[e.Id] = e.Danio
	end
end

return {
	ClaseId = CLASE,
	Categorias = categorias,
	Habilidades = habilidades,
	Balance = Balance,
	Parametros = Parametros,
	Danios = danios,
}
