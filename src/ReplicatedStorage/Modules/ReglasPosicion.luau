--!strict
-- ReglasPosicion: ¿es seguro devolver a alguien acá? (docs/combate.md,
-- «Lugar de regreso»). Regla pura: el servidor sondea el mundo (raycasts,
-- volúmenes, consultas a los sistemas de peligro) y le pasa los hechos; esta
-- regla decide. La usa Resurrecciones.PosicionSeguraParaReaparecer. Probada
-- en tests/posicion-segura.spec.luau.
--
-- Peligros reales del juego que se consultan (no se inventan otros):
--   * Trampas armadas (TrampasManager: de mazmorra y de jugadores).
--   * Suelo o volumen con la etiqueta SinReaparicion.
--   * Materiales mortales del terreno (ReaparicionConfig.MaterialesMortales).
--   * Vacío: por debajo de FallenPartsDestroyHeight o sin suelo.

local ReglasPosicion = {}

export type Suelo = {
	Material: string, -- Enum.Material.Name
	Etiquetado: boolean, -- SinReaparicion en la parte o un ancestro
	Anclado: boolean, -- Anchored o terreno
	Velocidad: number, -- |AssemblyLinearVelocity| (suelo que se mueve)
}

export type Sondeo = {
	Altura: number,
	LimiteInferior: number, -- FallenPartsDestroyHeight + margen
	MismaInstancia: boolean,
	Suelo: Suelo?, -- nil = no hay suelo debajo
	TechoBajo: boolean, -- algo sólido a menos de la altura de un personaje
	SinEspacio: boolean, -- algo sólido ocupando el lugar del cuerpo
	ZonaProhibida: boolean, -- dentro de un volumen SinReaparicion
	Peligros: { string }, -- motivos de los sistemas de peligro (trampas)
	-- Solo para los lugares alternativos: que se llegue desde la caída sin
	-- atravesar nada (puertas, rejas, paredes) y en el mismo piso.
	Visible: boolean,
	Desnivel: number,
}

export type Config = {
	MaterialesMortales: { string },
	VelocidadSueloMax: number,
	DesnivelMax: number,
	RadiosAlternativos: { number },
	DireccionesAlternativas: number,
}

-- nil = seguro; si no, el primer motivo.
function ReglasPosicion.Motivo(s: Sondeo, cfg: Config): string?
	if s.Altura ~= s.Altura or s.Altura < s.LimiteInferior then
		return "Vacio"
	end
	if not s.MismaInstancia then
		return "OtraInstancia"
	end
	if not s.Visible then
		return "SinLineaDeVision"
	end
	if s.Desnivel ~= s.Desnivel or s.Desnivel > cfg.DesnivelMax then
		return "Desnivel"
	end
	local suelo = s.Suelo
	if not suelo then
		return "SinSuelo"
	end
	if table.find(cfg.MaterialesMortales, suelo.Material) then
		return "SueloMortal"
	end
	if suelo.Etiquetado then
		return "SueloProhibido"
	end
	if not suelo.Anclado or suelo.Velocidad ~= suelo.Velocidad or suelo.Velocidad > cfg.VelocidadSueloMax then
		return "SueloInestable"
	end
	if s.TechoBajo then
		return "TechoBajo"
	end
	if s.SinEspacio then
		return "SinEspacio"
	end
	if s.ZonaProhibida then
		return "ZonaProhibida"
	end
	if #s.Peligros > 0 then
		return `Peligro:{s.Peligros[1]}`
	end
	return nil
end

-- Lugares a probar: el de la caída primero y después anillos alrededor
-- (cerca, en la misma zona: nunca otro mapa).
function ReglasPosicion.Candidatos(origen: Vector3, cfg: Config): { Vector3 }
	local lista = { origen }
	local n = math.max(1, cfg.DireccionesAlternativas)
	for _, r in cfg.RadiosAlternativos do
		for k = 0, n - 1 do
			local a = (k / n) * 2 * math.pi
			table.insert(lista, origen + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
		end
	end
	return lista
end

-- El primer lugar seguro (o nil y el motivo del lugar de la caída). Si no
-- hay ninguno, el que llama usa el punto de reaparición legítimo.
function ReglasPosicion.Elegir(candidatos: { Vector3 }, sondear: (Vector3) -> Sondeo, cfg: Config): (Vector3?, string?)
	local primero: string? = nil
	for i, pos in candidatos do
		local motivo = ReglasPosicion.Motivo(sondear(pos), cfg)
		if motivo == nil then
			return pos, if i == 1 then nil else "Alternativo"
		end
		if i == 1 then
			primero = motivo
		end
	end
	return nil, primero
end

return ReglasPosicion
