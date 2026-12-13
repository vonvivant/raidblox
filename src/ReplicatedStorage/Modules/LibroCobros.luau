--!strict
-- LibroCobros: qué se cobró por cada ejecución de una habilidad y si se
-- puede devolver (hito L.11 del Bardo, 13/12). Puro: lo usa
-- CombatManager.Reembolsar y lo prueban tests/reembolsos-cambio-clase.spec.luau.
--
-- Antes había un solo número por (combatiente, habilidad) y, si faltaba,
-- `Reembolsar` recalculaba un costo hipotético: devolvía maná que nunca se
-- cobró (un segundo reembolso de la misma ejecución, o una ejecución pisada
-- por otra) y, si el jugador había cambiado de clase, acreditaba el costo de
-- una habilidad del Bardo en el recurso de la clase nueva. Ahora:
--   * cada cobro queda anotado aparte, con su costo efectivo real, la clase
--     y la "generación de clase" del pagador, y la recarga que puso;
--   * un reembolso consume UN cobro (el pedido por número o, sin número, el
--     MÁS NUEVO: los llamadores devuelven en el mismo cuadro en que se
--     cobró, así que es el de la ejecución que falló; un cobro viejo de una
--     ejecución que sí salió no se toca): nunca se devuelve más de lo
--     cobrado ni dos veces lo mismo;
--   * sin cobro anotado no se devuelve nada (no hay costo hipotético);
--   * si el pagador cambió de clase (aunque haya vuelto a la misma), murió o
--     se desconectó, no se devuelve nada: ni maná ni recarga;
--   * la recarga solo se borra si sigue siendo la que puso ESA ejecución.

local LibroCobros = {}

-- Cuántos cobros pendientes se recuerdan por habilidad y por cuánto tiempo.
-- Los reembolsos legítimos llegan en el mismo cuadro o a los pocos segundos
-- (un proyectil que no sale, una invocación que no aparece, la Danza antes
-- del primer pulso); más allá de esto un cobro ya no se puede devolver.
LibroCobros.MaximoPorHabilidad = 8
LibroCobros.Vigencia = 30

export type Cobro = {
	Seq: number,
	Habilidad: string,
	Costo: number, -- lo que se descontó de verdad (costo efectivo)
	Clase: string?, -- clase del pagador al cobrar (nil: un NPC)
	Generacion: number, -- generación de clase del pagador al cobrar
	Hasta: number, -- recarga que puso este cobro (hora del servidor)
	En: number, -- cuándo se cobró
}

export type Libro = {
	Seq: number,
	Pendientes: { [string]: { Cobro } },
}

-- Por qué se devuelve o no.
export type Decision = "Reembolsar" | "SinCobro" | "OtraClase" | "Muerto" | "Desconectado"

function LibroCobros.Nuevo(): Libro
	return { Seq = 0, Pendientes = {} }
end

-- Anota un cobro y devuelve su número.
function LibroCobros.Anotar(
	libro: Libro,
	habilidad: string,
	costo: number,
	clase: string?,
	generacion: number,
	hasta: number,
	ahora: number
): number
	libro.Seq += 1
	local lista = libro.Pendientes[habilidad]
	if not lista then
		lista = {}
		libro.Pendientes[habilidad] = lista
	end
	table.insert(lista, {
		Seq = libro.Seq,
		Habilidad = habilidad,
		Costo = math.max(0, costo),
		Clase = clase,
		Generacion = generacion,
		Hasta = hasta,
		En = ahora,
	})
	while #lista > LibroCobros.MaximoPorHabilidad do
		table.remove(lista, 1)
	end
	return libro.Seq
end

-- Número del último cobro vigente de una habilidad (para atar un reembolso
-- posterior a esa ejecución concreta, como la Danza de la Muerte).
function LibroCobros.Ultimo(libro: Libro, habilidad: string): number?
	local lista = libro.Pendientes[habilidad]
	local ultimo = if lista then lista[#lista] else nil
	return if ultimo then ultimo.Seq else nil
end

-- Saca del libro el cobro a devolver: el pedido por número o, sin número, el
-- más nuevo vigente (el de la ejecución en curso; revisión L.11). Lo vencido
-- se descarta. Sacarlo es lo que impide devolverlo dos veces.
function LibroCobros.Tomar(libro: Libro, habilidad: string, seq: number?, ahora: number): Cobro?
	local lista = libro.Pendientes[habilidad]
	if not lista then
		return nil
	end
	local i = 1
	while i <= #lista do
		if ahora - lista[i].En > LibroCobros.Vigencia then
			table.remove(lista, i)
		else
			i += 1
		end
	end
	local elegido: Cobro? = nil
	for j = #lista, 1, -1 do
		local cobro = lista[j]
		if seq == nil or cobro.Seq == seq then
			elegido = cobro
			table.remove(lista, j)
			break
		end
	end
	if #lista == 0 then
		libro.Pendientes[habilidad] = nil
	end
	return elegido
end

-- Olvida todo lo pendiente (cambio de clase, muerte): nada de antes se
-- puede devolver después.
function LibroCobros.Vaciar(libro: Libro)
	table.clear(libro.Pendientes)
end

-- ¿Se devuelve este cobro al pagador tal como está ahora?
function LibroCobros.Decidir(
	cobro: Cobro?,
	claseActual: string?,
	generacionActual: number,
	vivo: boolean,
	conectado: boolean
): Decision
	if not cobro then
		return "SinCobro"
	end
	if not conectado then
		return "Desconectado"
	end
	if not vivo then
		return "Muerto"
	end
	if cobro.Clase ~= claseActual or cobro.Generacion ~= generacionActual then
		return "OtraClase"
	end
	return "Reembolsar"
end

-- ¿La recarga actual es la que puso este cobro? Si otra ejecución (o la
-- clase nueva) ya puso otra, no se toca.
function LibroCobros.EsSuRecarga(cobro: Cobro, actual: number?): boolean
	return actual ~= nil and actual == cobro.Hasta
end

return LibroCobros
