--!strict
-- Valida un modelo ANTES de clonarlo o parentarlo a algo que ejecuta.
--
-- Por qué existe: un modelo importado del Creator Store o de cualquier fuente
-- externa es contenido de un desconocido. Detectarle un script después de
-- haberlo parenteado al Workspace no sirve de nada: en ese momento ya corrió.
-- Así que el orden no es negociable, y está impuesto por la forma de la API:
-- `ClonarSiAprueba` es el único camino sancionado para obtener una copia, y
-- revisa el ORIGEN antes de clonar. `Revisar` por su cuenta no clona nada.
--
-- Entre la revisión y el clon no hay un solo yield, así que nada puede meterle
-- un script en el medio. Si alguna vez hay que agregar un paso ahí, tiene que
-- ser sin ceder el hilo o la garantía se cae.
--
-- Lo que este módulo NO hace, y conviene tenerlo claro:
--
-- * No lee el código de los scripts que encuentra. Informa su clase y su
--   nombre. Saber que hay un script es lo que decide el rechazo; leerlo no
--   cambiaría la decisión, y no tengo forma de juzgar con certeza si un script
--   ajeno es malicioso. La regla es más simple y más segura: un modelo
--   funcional no lleva código adentro.
-- * No borra ni modifica nada del modelo. Si algo falla, se rechaza y se
--   informa; sacar el script lo hace su dueño.
-- * No prueba que el rig FUNCIONE. Revisa que tenga las piezas que debería.
--   Que la animación se vea bien, que el enemigo camine y que no se caiga del
--   mundo se ve con Play, y lo informa una persona.
--
-- Hoy nadie en el juego llama a este módulo: lo usa el auditor del Workspace.
-- La cadena de resolución de modelos (etapa F) todavía no está escrita.

local ValidadorModelo = {}

export type Resultado = {
	Aprobado: boolean,
	-- Motivos de rechazo: con cualquiera de estos, el modelo no se clona.
	Problemas: { string },
	-- Cosas que conviene mirar y no impiden usarlo.
	Avisos: { string },
}

local MAX_LISTADOS = 10

------------------------------------------------------------------------
-- Raíz
------------------------------------------------------------------------

function ValidadorModelo.RaizDe(modelo: Instance): BasePart?
	if modelo:IsA("BasePart") then
		return modelo
	end
	if not modelo:IsA("Model") then
		return nil
	end
	local primaria = modelo.PrimaryPart
	if primaria then
		return primaria
	end
	local raiz = modelo:FindFirstChild("HumanoidRootPart")
	return if raiz and raiz:IsA("BasePart") then raiz else nil
end

------------------------------------------------------------------------
-- Seguridad: nada de código ajeno
------------------------------------------------------------------------

local function revisarSeguridad(modelo: Instance, problemas: { string })
	local scripts: { string } = {}
	local remotes: { string } = {}
	for _, d in modelo:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			if #scripts < MAX_LISTADOS then
				table.insert(scripts, `{d.ClassName}:{d.Name}`)
			end
		elseif
			d:IsA("RemoteEvent")
			or d:IsA("RemoteFunction")
			or d:IsA("BindableEvent")
			or d:IsA("BindableFunction")
		then
			if #remotes < MAX_LISTADOS then
				table.insert(remotes, `{d.ClassName}:{d.Name}`)
			end
		end
	end
	if #scripts > 0 then
		table.insert(problemas, `SCRIPT_ADENTRO:{table.concat(scripts, ",")}`)
	end
	if #remotes > 0 then
		-- Un modelo visual no necesita canales de comunicación propios. Si los
		-- trae, o es un modelo que esperaba traer su lógica, o es algo peor.
		table.insert(problemas, `CANAL_ADENTRO:{table.concat(remotes, ",")}`)
	end
end

------------------------------------------------------------------------
-- Rig
------------------------------------------------------------------------
-- Sobre colisiones, que es donde la primera versión de esto se equivocaba:
--
-- NO se revisa `CanCollide`, ni de la raíz ni de las demás partes. Dos motivos.
-- Primero, lo normal en un rig es justamente que `HumanoidRootPart.CanCollide`
-- sea false y que colisionen las otras partes, así que marcarlo era un falso
-- positivo que además recomendaba lo contrario de lo correcto. Y segundo, el
-- motor reescribe `CanCollide` de las partes del personaje en tiempo de
-- ejecución, así que leerlo en modo edición no dice casi nada de lo que va a
-- pasar cuando el juego corra.
--
-- Lo que sí tiene sentido revisar es la ESTRUCTURA: que exista el torso, que es
-- la parte que el motor usa para detectar colisiones del humanoide con el
-- entorno. Si no hay torso, no hay nada con qué detectarlas. Que las colisiones
-- después se comporten bien se prueba con Play, y está en los criterios de la
-- prueba manual.

local function revisarRig(modelo: Model, problemas: { string }, avisos: { string })
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return -- no es un rig: no hay nada de esto que exigirle
	end

	if not humanoid:FindFirstChildOfClass("Animator") then
		table.insert(problemas, "RIG_SIN_ANIMATOR")
	end

	local esR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	-- Tipado explícito: con el `if ... then ... else` Luau infiere una unión de
	-- dos tipos de tabla distintos y después no deja recorrerla.
	local torsos: { string } = if esR15 then { "UpperTorso", "LowerTorso" } else { "Torso" }
	local faltantes: { string } = {}
	for _, nombre in torsos do
		if not modelo:FindFirstChild(nombre) then
			table.insert(faltantes, nombre)
		end
	end
	if #faltantes == #torsos then
		table.insert(
			problemas,
			`RIG_SIN_TORSO:declara_{humanoid.RigType.Name}_y_falta_{table.concat(faltantes, "_y_")}`
		)
	elseif #faltantes > 0 then
		table.insert(avisos, `RIG_TORSO_INCOMPLETO:falta_{table.concat(faltantes, "_y_")}`)
	end

	local motores = 0
	local sueltos: { string } = {}
	for _, d in modelo:GetDescendants() do
		if d:IsA("Motor6D") then
			motores += 1
			if d.Part0 == nil or d.Part1 == nil then
				if #sueltos < MAX_LISTADOS then
					table.insert(sueltos, d.Name)
				end
			end
		end
	end
	if motores == 0 then
		table.insert(problemas, "RIG_SIN_MOTOR6D")
	end
	if #sueltos > 0 then
		table.insert(problemas, `RIG_MOTOR_SUELTO:{table.concat(sueltos, ",")}`)
	end

	-- Una parte anclada en cualquier lugar del rig lo clava en el lugar. Se
	-- revisan todas y no solo la raíz: con una sola basta para que no camine.
	local ancladas: { string } = {}
	for _, d in modelo:GetDescendants() do
		if d:IsA("BasePart") and d.Anchored then
			if #ancladas < MAX_LISTADOS then
				table.insert(ancladas, d.Name)
			end
		end
	end
	if #ancladas > 0 then
		table.insert(problemas, `RIG_PARTE_ANCLADA:{table.concat(ancladas, ",")}`)
	end

	if humanoid.WalkSpeed <= 0 then
		table.insert(avisos, "RIG_VELOCIDAD_CERO:el_software_la_sobrescribe_igual")
	end
end

------------------------------------------------------------------------
-- Revisión
------------------------------------------------------------------------

-- Revisa un modelo sin tocarlo y sin clonarlo. No cede el hilo.
function ValidadorModelo.Revisar(modelo: Instance): Resultado
	local problemas: { string } = {}
	local avisos: { string } = {}

	if not modelo:IsA("Model") then
		table.insert(problemas, `NO_ES_MODEL:es_{modelo.ClassName}`)
		return { Aprobado = false, Problemas = problemas, Avisos = avisos }
	end

	if ValidadorModelo.RaizDe(modelo) == nil then
		table.insert(problemas, "SIN_RAIZ:ni_PrimaryPart_ni_HumanoidRootPart")
	end

	revisarSeguridad(modelo, problemas)
	revisarRig(modelo, problemas, avisos)

	local visual = modelo:GetAttribute("Visual")
	if typeof(visual) ~= "string" then
		table.insert(avisos, "SIN_ATRIBUTO_VISUAL:no_declara_si_es_placeholder_o_definitivo")
	end

	return { Aprobado = #problemas == 0, Problemas = problemas, Avisos = avisos }
end

-- El único camino sancionado para obtener una copia de un modelo de catálogo.
--
-- Revisa el ORIGEN y recién entonces clona. Si el origen no aprueba, devuelve
-- nil y nunca se crea la copia, así que un modelo con código adentro no llega a
-- existir dentro de un contenedor que ejecuta. Nunca parentea el resultado: eso
-- lo decide quien llama, con el modelo ya aprobado en la mano.
function ValidadorModelo.ClonarSiAprueba(origen: Instance): (Model?, Resultado)
	local resultado = ValidadorModelo.Revisar(origen)
	if not resultado.Aprobado then
		return nil, resultado
	end
	-- Sin yields entre la revisión y el clon: nadie puede meter un script en el
	-- medio. Si acá llegara a hacer falta un paso que ceda el hilo, hay que
	-- volver a revisar después de ese paso.
	local copia = (origen :: Model):Clone()
	return copia, resultado
end

return ValidadorModelo
