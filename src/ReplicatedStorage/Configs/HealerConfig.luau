--!strict
-- Las referencias de diseño no sustituyen los cuatro identificadores que ya usa el perfil.
local Tipos = require(script.Parent.HabilidadTipos)
local Balance = require(script.Parent.HealerBalanceConfig)

type Entrada = { Id: string, Nombre: string, Descripcion: string, Objetivo: Tipos.TipoObjetivo, Handler: string }

local entradas: { Entrada } = {
	{
		Id = "Castigo",
		Nombre = "Castigo",
		Descripcion = "Rayo de luz que daña a un enemigo.",
		Objetivo = "Enemigo",
		Handler = "Motor",
	},
	{
		Id = "Sanar",
		Nombre = "Sanar",
		Descripcion = "Cura directa sobre vos o un miembro de tu Party.",
		Objetivo = "Aliado",
		Handler = "Cura",
	},
	{
		Id = "Renovar",
		Nombre = "Renovar",
		Descripcion = "Cura en cinco pulsos cada 2 s.",
		Objetivo = "Aliado",
		Handler = "HoT",
	},
	{
		Id = "Plegaria",
		Nombre = "Plegaria",
		Descripcion = "Cura a tu Party cercana.",
		Objetivo = "AreaAliados",
		Handler = "CuraGrupo",
	},
	{
		Id = "HEALER_005",
		Nombre = "Toque de Pureza",
		Descripcion = "Quita un debilitamiento menor elegible.",
		Objetivo = "Aliado",
		Handler = "Disipar",
	},
	{
		Id = "HEALER_006",
		Nombre = "Alivio Espiritual",
		Descripcion = "Cura de emergencia instantánea.",
		Objetivo = "Aliado",
		Handler = "Cura",
	},
	{
		Id = "HEALER_007",
		Nombre = "Rezo Reconfortante",
		Descripcion = "Curación corta en tres pulsos.",
		Objetivo = "Aliado",
		Handler = "HoT",
	},
	{
		Id = "HEALER_008",
		Nombre = "Impulso Vital",
		Descripcion = "La próxima curación que reciba el aliado le cura un 30 % más (10 s, una sola vez).",
		Objetivo = "Aliado",
		Handler = "Impulso",
	},
	{
		Id = "HEALER_009",
		Nombre = "Onda de Sanación Mayor",
		Descripcion = "Cura a los compañeros con menos vida proporcional.",
		Objetivo = "AreaAliados",
		Handler = "CuraGrupo",
	},
	{
		Id = "HEALER_010",
		Nombre = "Manto de Consuelo",
		Descripcion = "Tu Party cercana recibe un 15 % menos de daño durante 8 s.",
		Objetivo = "AreaAliados",
		Handler = "Aura",
	},
	{
		Id = "HEALER_011",
		Nombre = "Purificación de Grupo",
		Descripcion = "Disipa debilitamientos menores y avanzados en tu Party.",
		Objetivo = "AreaAliados",
		Handler = "DisiparGrupo",
	},
	{
		Id = "HEALER_012",
		Nombre = "Marca de Rejuvenecimiento",
		Descripcion = "Curación reforzada durante 12 s.",
		Objetivo = "Aliado",
		Handler = "HoT",
	},
	{
		Id = "HEALER_013",
		Nombre = "Juramento de Rescate",
		Descripcion = "Durante 20 s, si la vida del compañero baja del 35 %, recibe una curación una sola vez.",
		Objetivo = "Aliado",
		Handler = "Rescate",
	},
	{
		Id = "HEALER_014",
		Nombre = "Resucitación Milagrosa",
		Descripcion = "Devuelve a la vida al compañero caído seleccionado.",
		Objetivo = "Propio",
		Handler = "Resucitar",
	},
	{
		Id = "HEALER_015",
		Nombre = "Escudo Reparador",
		Descripcion = "Absorbe daño hasta agotar el escudo o su duración.",
		Objetivo = "Aliado",
		Handler = "Escudo",
	},
	{
		Id = "HEALER_016",
		Nombre = "Círculo de Recuperación",
		Descripcion = "Cura en pulsos a tu Party dentro del círculo.",
		Objetivo = "Propio",
		Handler = "Zona",
	},
	{
		Id = "HEALER_017",
		Nombre = "Oleada de Vida",
		Descripcion = "Curación potente para toda la Party cercana.",
		Objetivo = "AreaAliados",
		Handler = "CuraGrupo",
	},
	{
		Id = "HEALER_018",
		Nombre = "Manantial de Vida",
		Descripcion = "Regeneración potente de vida para tu Party cercana, en cinco pulsos.",
		Objetivo = "AreaAliados",
		Handler = "HoTGrupo",
	},
	{
		Id = "HEALER_019",
		Nombre = "Purificación Superior",
		Descripcion = "Disipa efectos superiores elegibles en un compañero.",
		Objetivo = "Aliado",
		Handler = "Disipar",
	},
	{
		Id = "HEALER_020",
		Nombre = "Vínculo de Sanación",
		Descripcion = "Distribuye parte de tus curas efectivas entre compañeros enlazados.",
		Objetivo = "AreaAliados",
		Handler = "Vinculo",
	},
	{
		Id = "HEALER_021",
		Nombre = "Santuario Vital",
		Descripcion = "Cura y resiste debilitamientos elegibles dentro del santuario.",
		Objetivo = "Propio",
		Handler = "Zona",
	},
	{
		Id = "HEALER_022",
		Nombre = "Último Aliento",
		Descripcion = "Impide una caída por daño letal mientras la protección siga activa.",
		Objetivo = "Aliado",
		Handler = "Prevencion",
	},
	{
		Id = "HEALER_023",
		Nombre = "Oración de Emergencia",
		Descripcion = "Curación intensa para un aliado con vida crítica.",
		Objetivo = "Aliado",
		Handler = "CuraCritica",
	},
	{
		Id = "HEALER_024",
		Nombre = "Bendición de la Aurora",
		Descripcion = "Mejora la sanación recibida y acorta los debilitamientos disipables de tu Party.",
		Objetivo = "AreaAliados",
		Handler = "Aura",
	},
	{
		Id = "HEALER_025",
		Nombre = "Avatar de la Gracia",
		Descripcion = "Potencia tus curaciones, tu casteo y la resistencia a interrupciones elegibles.",
		Objetivo = "Propio",
		Handler = "Avatar",
	},
	{
		Id = "HEALER_026",
		Nombre = "Resurrección Masiva de Party",
		Descripcion = "Intenta devolver a la vida a hasta cinco compañeros caídos.",
		Objetivo = "Propio",
		Handler = "Resucitar",
	},
	{
		Id = "HEALER_027",
		Nombre = "Milagro de Restauración Plena",
		Descripcion = "Restaura hasta el máximo de vida a los integrantes vivos cerca.",
		Objetivo = "AreaAliados",
		Handler = "Plena",
	},
	{
		Id = "HEALER_028",
		Nombre = "Paraíso de Rejuvenecimiento",
		Descripcion = "Campo de curación, purificación selectiva y escudos pequeños con presupuesto.",
		Objetivo = "Propio",
		Handler = "Zona",
	},
	{
		Id = "HEALER_029",
		Nombre = "Manto de la Vida Eterna",
		Descripcion = "Protege una vez a cada integrante elegible contra daño letal.",
		Objetivo = "AreaAliados",
		Handler = "PrevencionGrupo",
	},
	{
		Id = "HEALER_030",
		Nombre = "El Legado del Primer Sanador",
		Descripcion = "Bendición de Party con curación, escudo, purificación y mitigación.",
		Objetivo = "AreaAliados",
		Handler = "Legado",
	},
}

local categorias = {
	{ Nombre = "I · Apoyo básico", Recarga = "2-3 s" },
	{ Nombre = "II · Recuperación avanzada", Recarga = "2 min" },
	{ Nombre = "III · Apoyo épico", Recarga = "10 min" },
	{ Nombre = "IV · Legendarias", Recarga = "20 min" },
}

local habilidades: { Tipos.Habilidad } = {}
local porId: { [string]: Balance.Ficha } = {}
for i, entrada in entradas do
	local f = Balance.Fichas[i]
	local cat = math.ceil(i / 8)
	local zona = entrada.Handler == "Zona"
	local efectos: { Tipos.Efecto } = {}
	if i == 1 then
		table.insert(
			efectos,
			{ Tipo = "Danio", Escuela = "Magico", Base = f.Base or 0, Escala = "Poder", Factor = f.Factor or 0 }
		)
	end
	habilidades[i] = {
		Id = entrada.Id,
		Ref = string.format("HEALER_%03d", i),
		Numero = i,
		Nombre = entrada.Nombre,
		Descripcion = entrada.Descripcion,
		Categoria = cat,
		CostoMana = f.Costo,
		Cooldown = f.Recarga,
		RecargaExacta = cat > 1,
		Rango = if entrada.Objetivo == "AreaAliados" then 0 else f.Alcance,
		Radio = if entrada.Objetivo == "AreaAliados" then f.Alcance else f.Radio,
		Centro = if entrada.Objetivo == "AreaAliados" then "Propio" else nil,
		TiempoCasteo = f.Casteo,
		Objetivo = entrada.Objetivo,
		Efectos = efectos,
		Especial = if i == 1 then nil else "HE_" .. entrada.Handler,
		ResuelveEspecial = i ~= 1,
		UsaApunte = zona,
		MismaInstancia = true,
		ObjetivoAliadoEstricto = entrada.Objetivo == "Aliado",
		SeleccionCaido = i == 14,
		RevalidarEspecial = i ~= 1,
	}
	porId[entrada.Id] = f
end

return {
	ClaseId = "Healer",
	Categorias = categorias,
	Habilidades = habilidades,
	Entradas = entradas,
	BalancePorId = porId,
}
