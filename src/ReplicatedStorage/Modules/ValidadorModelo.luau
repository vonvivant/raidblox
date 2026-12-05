--!strict
-- Valida un modelo ANTES de clonarlo o parentarlo a algo que ejecuta.
--
-- Por qué existe: un modelo importado del Creator Store o de cualquier fuente
-- externa es contenido de un desconocido. Detectarle un script después de
-- haberlo parenteado al Workspace no sirve de nada: en ese momento ya corrió.
-- Así que el orden no es negociable y está impuesto por la forma de la API:
-- `ClonarSiAprueba` es el único camino sancionado para obtener una copia, y
-- revisa el ORIGEN antes de clonar. `Revisar` por su cuenta no clona nada.
--
-- OJO, Y ESTO ES IMPORTANTE: este validador protege el camino que va de una
-- carpeta de almacenamiento (`ServerStorage`, `ReplicatedStorage`) al mundo. NO
-- protege el momento de la importación. Si alguien arrastra un modelo del
-- Creator Store directo al Workspace, sus scripts corren ahí mismo, antes de
-- que este módulo exista para esa instancia. El procedimiento seguro está en
-- docs/placeholders.md: importar siempre a una carpeta que no ejecuta, revisar,
-- y recién entonces usarlo.
--
-- TODAVÍA NADIE EN EL JUEGO LO LLAMA. Lo usa el auditor del Workspace, que solo
-- informa. La cadena de resolución de modelos (etapa F) es la que tiene que
-- pasar por `ClonarSiAprueba` en **todas** sus rutas; hasta que eso esté hecho,
-- la garantía existe en la forma de esta API pero ningún camino del juego la
-- ejerce, así que tampoco está probada en Roblox.
--
-- Lo que este módulo NO hace:
--
-- * No lee el código de los scripts que encuentra. Informa su clase y su
--   nombre. Saber que hay un script es lo que decide el rechazo; leerlo no
--   cambiaría la decisión, y no tengo forma de juzgar con certeza si un script
--   ajeno es malicioso. La regla es más simple y más segura: un modelo
--   funcional no lleva código adentro.
-- * No borra ni modifica nada del origen. Si algo falla, se rechaza y se
--   informa; sacar el script lo hace su dueño. (Sí destruye una COPIA propia
--   que salió incompleta: es basura que creó este módulo una línea antes.)
-- * No prueba que el rig FUNCIONE. Revisa que tenga las piezas que debería.
--   Que la animación se vea bien, que el enemigo camine y que no se caiga del
--   mundo se ve con Play, y lo informa una persona.
-- * No revisa colisiones. El motor reescribe `CanCollide` en las partes del
--   personaje en tiempo de ejecución, así que leerlo antes no predice nada.

local ValidadorModelo = {}

-- Qué va a hacer el software con este modelo. De eso depende qué se le exige:
-- a un NPC, un mob o un jefe el software les maneja la vida y el movimiento a
-- través del `Humanoid`, así que sin `Humanoid` no hay enemigo. Un cofre, un
-- nodo o una estación no necesitan nada de eso.
export type Categoria = "NPC" | "MOB" | "BOSS" | "OBJETO"

export type Resultado = {
	Categoria: Categoria,
	-- Motivos de rechazo: con cualquiera de estos, el modelo no se clona.
	Problemas: { string },
	-- Cosas que conviene mirar y no impiden usarlo.
	Avisos: { string },
	Aprobado: boolean,
	-- `true` solo si además de aprobar, la copia salió completa. `Revisar` lo
	-- deja en false porque no clona: solo `ClonarSiAprueba` puede afirmarlo.
	CopiaCompleta: boolean,
}

local MAX_LISTADOS = 10

local ES_PERSONAJE: { [string]: boolean } = {
	NPC = true,
	MOB = true,
	BOSS = true,
	OBJETO = false,
}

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
-- Seguridad y clonabilidad
------------------------------------------------------------------------
-- Las dos cosas se revisan en la misma pasada de descendientes: recorrer un
-- modelo grande dos veces no tiene sentido.
--
-- Sobre `Archivable`: `Clone()` devuelve nil si la instancia misma no es
-- archivable, y además **omite en silencio** los descendientes que no lo sean.
-- Lo segundo es lo peligroso: el clon se crea, parece bien, y le faltan partes.
-- Las dos cosas se revisan ANTES de clonar, que es cuando todavía se puede
-- decidir algo.

local function revisarDescendientes(modelo: Instance, problemas: { string }, avisos: { string })
	local scripts: { string } = {}
	local canales: { string } = {}
	local noArchivables: { string } = {}
	local cuantos = 0

	for _, d in modelo:GetDescendants() do
		cuantos += 1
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
			if #canales < MAX_LISTADOS then
				table.insert(canales, `{d.ClassName}:{d.Name}`)
			end
		end
		if d.Archivable == false and #noArchivables < MAX_LISTADOS then
			table.insert(noArchivables, d.Name)
		end
	end

	if #scripts > 0 then
		table.insert(problemas, `SCRIPT_ADENTRO:{table.concat(scripts, ",")}`)
	end
	if #canales > 0 then
		-- Un modelo visual no necesita canales de comunicación propios. Si los
		-- trae, o esperaba traer su lógica, o es algo peor.
		table.insert(problemas, `CANAL_ADENTRO:{table.concat(canales, ",")}`)
	end
	if #noArchivables > 0 then
		table.insert(problemas, `DESCENDIENTE_NO_ARCHIVABLE:{table.concat(noArchivables, ",")}`)
	end
	if cuantos == 0 then
		table.insert(avisos, "MODELO_VACIO:no_tiene_descendientes")
	end
end

------------------------------------------------------------------------
-- Rig
------------------------------------------------------------------------
-- Un rig animable en Roblox puede estar armado de más de una forma, así que no
-- se exige la estructura clásica:
--
-- * `Motor6D` entre partes: el R6/R15 clásico y los rigs personalizados de
--   partes separadas.
-- * `Bone` dentro de un MeshPart con skinning: `Bone` hereda de `Attachment`,
--   no de `Motor6D`, y un mesh con una jerarquía de Bones equivalente a un R15
--   reproduce animaciones R15 tal cual.
-- * Las dos juntas: los rigs híbridos existen y se usan (partes rígidas con
--   Motor6D más partes deformables con Bones).
--
-- Por eso la exigencia es "al menos un mecanismo de articulación", y los
-- nombres de las partes (`UpperTorso`, `Torso`) son un AVISO y no un rechazo:
-- un rig personalizado o skinneado legítimamente puede no tener ninguna parte
-- con esos nombres y funcionar perfecto.

local function revisarRig(modelo: Model, problemas: { string }, avisos: { string })
	local humanoid = modelo:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		table.insert(problemas, "SIN_HUMANOID:un_NPC_mob_o_jefe_lo_necesita_para_vida_y_movimiento")
		return
	end

	if not humanoid:FindFirstChildOfClass("Animator") then
		table.insert(problemas, "RIG_SIN_ANIMATOR")
	end

	local motores, huesos = 0, 0
	local sueltos: { string } = {}
	local ancladas: { string } = {}
	for _, d in modelo:GetDescendants() do
		if d:IsA("Motor6D") then
			motores += 1
			if d.Part0 == nil or d.Part1 == nil then
				if #sueltos < MAX_LISTADOS then
					table.insert(sueltos, d.Name)
				end
			end
		elseif d:IsA("Bone") then
			huesos += 1
		elseif d:IsA("BasePart") and d.Anchored then
			-- Se revisan todas las partes y no solo la raíz: con una sola
			-- anclada en cualquier lugar del rig, el modelo no camina.
			if #ancladas < MAX_LISTADOS then
				table.insert(ancladas, d.Name)
			end
		end
	end

	if motores == 0 and huesos == 0 then
		table.insert(problemas, "RIG_SIN_ARTICULACION:ni_Motor6D_ni_Bone")
	end
	if #sueltos > 0 then
		table.insert(problemas, `RIG_MOTOR_SUELTO:{table.concat(sueltos, ",")}`)
	end
	if #ancladas > 0 then
		table.insert(problemas, `RIG_PARTE_ANCLADA:{table.concat(ancladas, ",")}`)
	end

	-- Los nombres clásicos: aviso, nunca rechazo.
	local esR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	local torsos: { string } = if esR15 then { "UpperTorso", "LowerTorso" } else { "Torso" }
	local faltantes: { string } = {}
	for _, nombre in torsos do
		if not modelo:FindFirstChild(nombre) then
			table.insert(faltantes, nombre)
		end
	end
	if #faltantes > 0 then
		table.insert(avisos, `RIG_SIN_TORSO_CLASICO:falta_{table.concat(faltantes, "_y_")}_normal_en_rig_personalizado`)
	end
	if humanoid.WalkSpeed <= 0 then
		table.insert(avisos, "RIG_VELOCIDAD_CERO:el_software_la_sobrescribe_igual")
	end
end

------------------------------------------------------------------------
-- Revisión
------------------------------------------------------------------------

-- Deduce la categoría cuando no la dan: si tiene Humanoid, es un personaje.
local function deducirCategoria(modelo: Instance): Categoria
	if modelo:IsA("Model") and modelo:FindFirstChildOfClass("Humanoid") then
		return "MOB"
	end
	return "OBJETO"
end

-- Revisa un modelo sin tocarlo y sin clonarlo. No cede el hilo.
--
-- `categoria` decide qué se le exige. Si no se pasa, se deduce de la presencia
-- de un `Humanoid` y queda un aviso diciendo que se dedujo: conviene pasarla.
function ValidadorModelo.Revisar(modelo: Instance, categoria: Categoria?): Resultado
	local problemas: { string } = {}
	local avisos: { string } = {}
	local cat: Categoria = categoria or deducirCategoria(modelo)
	if categoria == nil then
		table.insert(avisos, `CATEGORIA_DEDUCIDA:{cat}`)
	end

	if not modelo:IsA("Model") then
		table.insert(problemas, `NO_ES_MODEL:es_{modelo.ClassName}`)
		return {
			Categoria = cat,
			Problemas = problemas,
			Avisos = avisos,
			Aprobado = false,
			CopiaCompleta = false,
		}
	end

	if modelo.Archivable == false then
		-- Clone() sobre esto devuelve nil: no hay copia posible.
		table.insert(problemas, "NO_ARCHIVABLE:Clone_devolveria_nil")
	end

	if ValidadorModelo.RaizDe(modelo) == nil then
		table.insert(problemas, "SIN_RAIZ:ni_PrimaryPart_ni_HumanoidRootPart")
	end

	revisarDescendientes(modelo, problemas, avisos)

	if ES_PERSONAJE[cat] then
		revisarRig(modelo, problemas, avisos)
	elseif modelo:FindFirstChildOfClass("Humanoid") then
		-- Un objeto con Humanoid es raro pero no es un problema: se informa como
		-- aviso, sin exigirle nada de personaje.
		local comoSiFuera: { string } = {}
		revisarRig(modelo, comoSiFuera, avisos)
		for _, p in comoSiFuera do
			table.insert(avisos, `rig_informativo:{p}`)
		end
	end

	local visual = modelo:GetAttribute("Visual")
	if typeof(visual) ~= "string" then
		table.insert(avisos, "SIN_ATRIBUTO_VISUAL:no_declara_si_es_placeholder_o_definitivo")
	end

	return {
		Categoria = cat,
		Problemas = problemas,
		Avisos = avisos,
		Aprobado = #problemas == 0,
		CopiaCompleta = false, -- `Revisar` no clona: no puede afirmarlo
	}
end

-- El único camino sancionado para obtener una copia de un modelo de catálogo.
--
-- Revisa el ORIGEN y recién entonces clona. Si el origen no aprueba, devuelve
-- nil y la copia nunca se crea, así que un modelo con código adentro no llega a
-- existir dentro de un contenedor que ejecuta. Nunca parentea el resultado: eso
-- lo decide quien llama, con el modelo ya aprobado en la mano.
--
-- Y no informa aprobación funcional si la copia salió incompleta: después de
-- clonar compara la cuenta de descendientes y, si falta alguno, descarta la
-- copia. Puede pasar aunque la revisión haya aprobado, porque `Clone` omite en
-- silencio lo que no sea archivable y porque el motor podría omitir algo por un
-- motivo que no vimos venir. Una copia a la que le faltan partes es peor que
-- ninguna: anda a medias y nadie sabe por qué.
function ValidadorModelo.ClonarSiAprueba(origen: Instance, categoria: Categoria?): (Model?, Resultado)
	local resultado = ValidadorModelo.Revisar(origen, categoria)
	if not resultado.Aprobado then
		return nil, resultado
	end

	-- Sin yields entre la revisión y el clon: nadie puede meterle un script en
	-- el medio. Si acá llegara a hacer falta un paso que ceda el hilo, hay que
	-- volver a revisar después de ese paso.
	local esperados = #origen:GetDescendants()
	local copia: Model? = (origen :: Model):Clone()

	if copia == nil then
		-- No debería pasar (la revisión ya miró `Archivable`), pero `Clone`
		-- puede devolver nil y conviene no confiar en que el tipo lo impida.
		table.insert(resultado.Problemas, "CLON_NULO:Clone_devolvio_nil")
		resultado.Aprobado = false
		return nil, resultado
	end

	local obtenidos = #copia:GetDescendants()
	if obtenidos ~= esperados then
		-- Se destruye la copia incompleta: es basura que creó este módulo una
		-- línea antes, no contenido de nadie.
		copia:Destroy()
		table.insert(resultado.Problemas, `COPIA_INCOMPLETA:esperaba_{esperados}_descendientes_y_salieron_{obtenidos}`)
		resultado.Aprobado = false
		return nil, resultado
	end

	resultado.CopiaCompleta = true
	return copia, resultado
end

return ValidadorModelo
