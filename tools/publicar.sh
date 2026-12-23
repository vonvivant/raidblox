#!/usr/bin/env bash
# Commitea y empuja a la rama de trabajo SOLO si la verificación sale APROBADO.
#
#   ./tools/publicar.sh -m "mensaje"        commitea todo el árbol (git add -A)
#   ./tools/publicar.sh -F archivo-mensaje  idem, con el mensaje en un archivo
#
# Orden (cualquier paso que no sale bien detiene todo, sin commit ni push):
#   1. la rama actual es la de trabajo (RAMA) y hay cambios;
#   2. el HEAD local es igual al remoto: no se pisan cambios de otro;
#   3. ./tools/verificar.sh termina en APROBADO (código 0). FALLIDO (1),
#      INCOMPLETO (3) o cualquier otro código detienen la publicación;
#   4. commit; se vuelve a comparar con el remoto; push sin --force;
#   5. se comprueba que el remoto quedó en el commit nuevo.
#
# No fusiona ni publica nada. No hay opción para saltear la verificación: una
# excepción la autoriza el dueño por escrito y se hace a mano, dejando
# constancia del motivo en CHANGELOG.md (ver tools/README.md).

set -uo pipefail

RAMA="${RAMA_PUBLICAR:-fase-4-economia}"
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ"

MENSAJE=""
ARCHIVO=""
while [ $# -gt 0 ]; do
	case "$1" in
		-m) MENSAJE="${2:-}"; shift 2 ;;
		-F) ARCHIVO="${2:-}"; shift 2 ;;
		-h|--help) sed -n '2,18p' "${BASH_SOURCE[0]}" | sed 's/^# \?//'; exit 0 ;;
		*) echo "Opción desconocida: $1"; exit 2 ;;
	esac
done
if [ -z "$MENSAJE" ] && { [ -z "$ARCHIVO" ] || [ ! -s "$ARCHIVO" ]; }; then
	echo "Falta el mensaje (-m o -F)."; exit 2
fi

parar() { printf '\033[31mNo se publicó: %s\033[0m\n' "$1"; exit "${2:-1}"; }

ACTUAL="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || parar "no es un repositorio git"
[ "$ACTUAL" = "$RAMA" ] || parar "la rama actual es '$ACTUAL', no '$RAMA'"
[ -n "$(git status --porcelain)" ] || parar "no hay cambios para commitear"

git fetch -q origin "$RAMA" || parar "no pude leer el remoto"
[ "$(git rev-parse HEAD)" = "$(git rev-parse "origin/$RAMA")" ] \
	|| parar "el remoto tiene otro HEAD ($(git rev-parse --short "origin/$RAMA")); integrá esos cambios primero"

./tools/verificar.sh
RC=$?
case "$RC" in
	0) ;;
	1) parar "verificación FALLIDA" 1 ;;
	3) parar "verificación INCOMPLETA" 3 ;;
	*) parar "la verificación terminó con código $RC" 1 ;;
esac

git add -A || parar "git add falló"
if [ -n "$ARCHIVO" ]; then
	git commit -q -F "$ARCHIVO" || parar "git commit falló"
else
	git commit -q -m "$MENSAJE" || parar "git commit falló"
fi

git fetch -q origin "$RAMA" || parar "no pude releer el remoto (el commit quedó local)"
[ "$(git rev-parse HEAD~1)" = "$(git rev-parse "origin/$RAMA")" ] \
	|| parar "el remoto cambió durante la verificación (el commit quedó local, sin push)"
git push -q origin "$RAMA" || parar "git push falló (el commit quedó local)"
git fetch -q origin "$RAMA"
[ "$(git rev-parse HEAD)" = "$(git rev-parse "origin/$RAMA")" ] || parar "el remoto no quedó en el commit nuevo"
printf '\033[32mPublicado %s en origin/%s (sin fusionar).\033[0m\n' "$(git rev-parse --short HEAD)" "$RAMA"
