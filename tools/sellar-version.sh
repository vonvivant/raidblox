#!/usr/bin/env bash
# Escribe src/ReplicatedStorage/Version.luau con el estado real de git.
#
#   ./tools/sellar-version.sh            sella con el commit actual
#   ./tools/sellar-version.sh --limpiar  vuelve a "sin-sellar"
#
# Se corre ANTES de sincronizar y publicar, para que el place sepa qué código
# tiene. El archivo sellado se commitea: así queda registrado qué se publicó.
set -uo pipefail
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ"
DESTINO="src/ReplicatedStorage/Version.luau"

if [ "${1:-}" = "--limpiar" ]; then
	RAMA="sin-sellar"; COMMIT="sin-sellar"; ETIQUETA="sin-sellar"; FECHA="sin-sellar"
else
	RAMA="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo desconocida)"
	COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo desconocido)"
	ETIQUETA="$(git describe --tags --exact-match 2>/dev/null || echo sin-etiqueta)"
	FECHA="$(date -u +%Y-%m-%dT%H:%MZ)"
	if [ -n "$(git status --porcelain src/ 2>/dev/null)" ]; then
		COMMIT="$COMMIT+sucio"
	fi
fi

python3 - "$DESTINO" "$RAMA" "$COMMIT" "$ETIQUETA" "$FECHA" <<'PY'
import sys, pathlib, re
destino, rama, commit, etiqueta, fecha = sys.argv[1:6]
p = pathlib.Path(destino)
t = p.read_text(encoding="utf-8")
for clave, valor in (("Rama", rama), ("Commit", commit), ("Etiqueta", etiqueta), ("Fecha", fecha)):
    t = re.sub(rf'(\t{clave} = ")[^"]*(")', rf'\g<1>{valor}\g<2>', t, count=1)
p.write_text(t, encoding="utf-8")
PY

echo "Sellado: rama=$RAMA commit=$COMMIT etiqueta=$ETIQUETA"
if [ "${COMMIT}" != "${COMMIT%+sucio}" ]; then
	echo "AVISO: hay cambios sin commitear en src/. El sello dice '+sucio' a propósito:"
	echo "       lo que corra en el place no coincide exactamente con ningún commit."
fi
