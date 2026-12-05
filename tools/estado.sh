#!/usr/bin/env bash
# Genera docs/estado-git.md con el estado real del repositorio.
#
#   ./tools/estado.sh
#
# Existe porque un commit escrito a mano en un documento queda viejo en el
# momento siguiente, y después nadie sabe si lo que lee es el estado actual o una
# foto de hace tres sesiones. Ningún otro documento del repo repite estos datos:
# todos apuntan acá.
#
# Lo corre `./tools/verificar.sh`. El estado de los PR necesita `gh`; sin él, esa
# sección dice que no se pudo consultar, en vez de inventarla.
set -uo pipefail
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ"
DESTINO="docs/estado-git.md"

RAMA="$(git rev-parse --abbrev-ref HEAD)"
COMMIT="$(git rev-parse --short HEAD)"
FECHA_COMMIT="$(git log -1 --format=%cd --date=format:'%Y-%m-%d %H:%M')"
ASUNTO="$(git log -1 --format=%s)"
SUCIO="$(git status --porcelain | wc -l | tr -d ' ')"
REMOTO="$(git ls-remote origin "$RAMA" 2>/dev/null | cut -c1-7)"
SELLO="$(grep -oP '(?<=Commit = ")[^"]*' src/ReplicatedStorage/Version.luau 2>/dev/null || echo '?')"

{
	echo "# Estado del repositorio"
	echo
	echo "**Documento generado.** Lo produce \`./tools/estado.sh\` desde git. No lo edites a mano, y no copies"
	echo "estos datos a otro documento: un commit escrito a mano queda viejo en la sesión siguiente. Los demás"
	echo "documentos apuntan acá."
	echo
	echo "Generado: $(date -u +'%Y-%m-%d %H:%M')Z"
	echo
	echo "## Rama de trabajo"
	echo
	echo "| | |"
	echo "| --- | --- |"
	echo "| Rama | \`$RAMA\` |"
	echo "| Último commit | \`$COMMIT\` — $ASUNTO |"
	echo "| Fecha | $FECHA_COMMIT |"
	if [ -n "$REMOTO" ]; then
		if [ "$REMOTO" = "$COMMIT" ]; then
			echo "| Remoto | al día (\`$REMOTO\`) |"
		else
			echo "| Remoto | **distinto**: local \`$COMMIT\`, remoto \`$REMOTO\` — falta pushear o traer |"
		fi
	else
		echo "| Remoto | no pude consultarlo |"
	fi
	if [ "$SUCIO" = "0" ]; then
		echo "| Archivos sin commitear | ninguno |"
	else
		echo "| Archivos sin commitear | **$SUCIO** |"
	fi
	echo "| Sello de versión | \`$SELLO\` (lo que diría un place sincronizado ahora) |"
	echo
	echo "## Pull requests"
	echo
	if command -v gh >/dev/null 2>&1 && gh api "repos/{owner}/{repo}/pulls" --jq '.[0].number' >/dev/null 2>&1; then
		echo "| PR | De | A | Estado | Fusionado |"
		echo "|---|---|---|---|---|"
		gh api "repos/{owner}/{repo}/pulls?state=all&per_page=20" \
			--jq '.[] | "| #\(.number) | `\(.head.ref)` | `\(.base.ref)` | \(.state) | \(if .merged_at then .merged_at else "**no**" end) |"' \
			2>/dev/null || echo "| — | — | — | no pude consultarlo | — |"
	else
		echo "No pude consultar los PR (hace falta \`gh\` autenticado). Mirá"
		echo "https://github.com/vonvivant/raidblox/pulls"
	fi
	echo
	echo "## Qué significa"
	echo
	echo "- **Nada está publicado** salvo que un place diga lo contrario en su sello de versión."
	echo "- Un cambio en esta rama **no está en \`main\`** hasta que los dos PR se fusionen, en orden: #1 primero."
	echo "- Si \"Archivos sin commitear\" no es ninguno y el remoto está al día, lo que ves en GitHub es lo que hay."
	echo "- El sello de versión se pone con \`./tools/sellar-version.sh\` antes de publicar. Si dice \`sin-sellar\`,"
	echo "  cualquier place sincronizado está corriendo una copia en vivo de tu disco, no una versión reproducible."
} > "$DESTINO"

echo "$DESTINO actualizado: rama $RAMA, commit $COMMIT, $SUCIO sin commitear"
