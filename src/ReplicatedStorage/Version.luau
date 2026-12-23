--!strict
-- Sello de versión: qué código es exactamente el que está corriendo.
--
-- Sin esto, un log de F9 no se puede interpretar. El repositorio tiene varias
-- ramas con distinto nivel de implementación, así que "funciona" no significa
-- nada hasta saber qué commit produjo ese log. Y una funcionalidad no está
-- probada si la versión que corrió no la contiene.
--
-- Lo llena `./tools/sellar-version.sh` desde git, justo antes de publicar. Si
-- dice "sin-sellar", el place está corriendo una sincronización en vivo de Rojo
-- y no una versión publicada: sirve para desarrollar, no para afirmar nada.
--
-- Lo lee el auditor del Workspace (y, cuando se apruebe, el arranque).

return {
	Rama = "sin-sellar",
	Commit = "sin-sellar",
	Etiqueta = "sin-sellar",
	Fecha = "sin-sellar",
}
