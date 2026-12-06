#!/usr/bin/env bash
# Verificación completa del proyecto. Corre local, sin servicios externos.
#
#   ./tools/verificar.sh              formato, tipos, lint y las tres tandas de pruebas
#   ./tools/verificar.sh --formatear  además reescribe los archivos mal formateados
#   ./tools/verificar.sh --rapido     saltea las pruebas que necesitan el intérprete luau
#
# En Windows se corre desde Git Bash (viene con Git para Windows), parado en la
# carpeta del repo. Las herramientas se buscan en este orden: PATH, rokit, y
# ~/tools. Si falta alguna, el paso se saltea con un aviso claro en vez de
# fallar en silencio: un paso salteado nunca se cuenta como aprobado.
#
# Versiones fijadas en rokit.toml. Para instalarlas: `rokit install`.

set -uo pipefail

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ"

FORMATEAR=0
RAPIDO=0
for arg in "$@"; do
	case "$arg" in
		--formatear) FORMATEAR=1 ;;
		--rapido) RAPIDO=1 ;;
		-h|--help) sed -n '2,15p' "${BASH_SOURCE[0]}" | sed 's/^# \?//'; exit 0 ;;
		*) echo "Opción desconocida: $arg (probá --help)"; exit 2 ;;
	esac
done

FALLAS=0
SALTEADOS=()

paso() { printf '\n\033[1m── %s\033[0m\n' "$1"; }
ok() { printf '   \033[32mok\033[0m %s\n' "$1"; }
mal() { printf '   \033[31m✗\033[0m %s\n' "$1"; FALLAS=$((FALLAS + 1)); }
salteo() { printf '   \033[33m—\033[0m %s\n' "$1"; SALTEADOS+=("$1"); }

# Busca un ejecutable en PATH, en rokit o en ~/tools. Imprime la ruta o nada.
buscar() {
	local nombre="$1"
	if command -v "$nombre" >/dev/null 2>&1; then echo "$nombre"; return 0; fi
	if command -v rokit >/dev/null 2>&1 && rokit list 2>/dev/null | grep -qi "$nombre"; then
		echo "rokit run $nombre"; return 0
	fi
	for cand in "$HOME/tools/$nombre" "$HOME/tools/$nombre.exe" "./$nombre" "./$nombre.exe"; do
		if [ -x "$cand" ]; then echo "$cand"; return 0; fi
	done
	return 1
}

######################################################################
paso "Formato (StyLua)"
######################################################################
if STYLUA="$(buscar stylua)"; then
	if [ "$FORMATEAR" = 1 ]; then
		if $STYLUA src tests --glob '**/*.luau' --glob '!**/Packages/**' >/dev/null 2>&1; then
			ok "archivos reformateados"
		else
			mal "StyLua falló al reformatear"
		fi
	else
		SALIDA="$($STYLUA --check src tests --glob '**/*.luau' --glob '!**/Packages/**' 2>&1)"
		if [ -z "$SALIDA" ]; then
			ok "formato correcto"
		else
			mal "hay archivos sin formatear (corré ./tools/verificar.sh --formatear)"
			echo "$SALIDA" | head -20 | sed 's/^/      /'
		fi
	fi
else
	salteo "StyLua no encontrado — instalá con 'rokit install'"
fi

######################################################################
paso "Tipos estrictos (luau-lsp)"
######################################################################
if LSP="$(buscar luau-lsp)"; then
	# El sourcemap le dice a luau-lsp qué instancia es cada archivo, y es lo que
	# hace que los `require(script.Parent...)` se resuelvan. Lo genera Rojo, que
	# es la fuente de verdad del árbol; si no está, usamos el generador propio
	# (mismo resultado para este proyecto, sin leer default.project.json).
	SOURCEMAP=0
	if ROJO="$(buscar rojo)"; then
		if $ROJO sourcemap default.project.json --output sourcemap.json >/dev/null 2>&1; then
			SOURCEMAP=1
		fi
	fi
	if [ "$SOURCEMAP" = 0 ] && command -v python3 >/dev/null 2>&1; then
		if python3 tools/gensourcemap.py . >/dev/null 2>&1; then SOURCEMAP=1; fi
	fi

	DEFS=""
	if [ -f tools/globalTypes.d.luau ]; then
		DEFS="--definitions=tools/globalTypes.d.luau"
	elif [ -f "$HOME/tools/globalTypes.d.luau" ]; then
		DEFS="--definitions=$HOME/tools/globalTypes.d.luau"
	fi

	if [ "$SOURCEMAP" = 0 ]; then
		salteo "no pude generar sourcemap.json (falta rojo y python3)"
	elif [ -z "$DEFS" ]; then
		salteo "falta tools/globalTypes.d.luau (ver tools/README.md)"
	else
		# Solo src: los .spec.luau de tests/ usan globales que inyecta el arnés
		# (prueba, exigir, cargar) y luau-lsp no tiene por qué conocerlos.
		ARCHIVOS=$(find src -name '*.luau' -not -path '*Packages*')
		# shellcheck disable=SC2086
		SALIDA="$($LSP analyze $DEFS --sourcemap=sourcemap.json $ARCHIVOS 2>&1 \
			| grep -E '^(/|src/|tests/)' | sed "s#$RAIZ/##" | sort -u | cut -c1-300)"
		if [ -z "$SALIDA" ]; then
			ok "0 errores de tipo"
		else
			mal "$(echo "$SALIDA" | wc -l | tr -d ' ') problemas de tipo"
			echo "$SALIDA" | head -30 | sed 's/^/      /'
		fi
	fi
	rm -f sourcemap.json
else
	salteo "luau-lsp no encontrado — instalá con 'rokit install'"
fi

######################################################################
paso "Lint (selene)"
######################################################################
if SELENE="$(buscar selene)"; then
	# `std = "roblox"` baja el volcado de la API de Roblox la primera vez. Si no
	# hay red (contenedores, CI sin salida), caemos a la biblioteca mínima que
	# viene en tools/: alcanza para las reglas de estilo y de variables, pero NO
	# conoce la API de Roblox, así que la cobertura es menor. Se avisa.
	# Solo src, por lo mismo que luau-lsp: tests/ corre con globales inyectados.
	SALIDA="$($SELENE src 2>&1)"
	if echo "$SALIDA" | grep -q "Could not collect standard library"; then
		TMP="$(mktemp -d)"
		cp -r src "$TMP/" 2>/dev/null
		cp tools/roblox_min.yml "$TMP/"
		printf 'std = "roblox_min"\nexclude = ["src/ServerScriptService/Packages/*"]\n' > "$TMP/selene.toml"
		SALIDA="$( (cd "$TMP" && $SELENE src 2>&1) )"
		printf '   \033[33m!\033[0m sin red para la API de Roblox: lint con biblioteca mínima (cobertura menor)\n'
		rm -rf "$TMP"
	fi
	# Se leen los contadores del resumen y no se adivina el formato de cada
	# hallazgo: selene los imprime distinto según el estilo de visualización, y
	# una vez ya me dio "ok" con 1227 errores por mirar el prefijo equivocado.
	if echo "$SALIDA" | grep -q '^Results:'; then
		CUENTAS="$(echo "$SALIDA" | grep -A3 '^Results:' | grep -oE '^[0-9]+' | tr '\n' '+' )0"
		if [ "$((CUENTAS))" -eq 0 ]; then
			ok "0 errores, 0 warnings, 0 errores de parseo"
		else
			mal "selene encontró $((CUENTAS)) problema(s)"
			echo "$SALIDA" | grep -vE '^(Results:|[0-9]+ (errors|warnings|parse errors))$' | head -30 | sed 's/^/      /'
		fi
	else
		mal "selene no terminó bien"
		echo "$SALIDA" | head -10 | sed 's/^/      /'
	fi
else
	salteo "selene no encontrado — instalá con 'rokit install'"
fi

######################################################################
paso "Reglas estáticas (no necesitan luau)"
######################################################################
if command -v python3 >/dev/null 2>&1; then
	if python3 tests/estaticas.py; then ok "reglas estáticas"; else mal "reglas estáticas"; fi
	# Las reglas se prueban a sí mismas: una regla que nunca se ejercitó contra
	# un caso que debería fallar no es una regla, es una función que devuelve
	# una lista vacía. Esta autoprueba encontró dos bugs de la regla 7 el
	# mismo día que se escribió.
	if python3 tests/autoprueba_estaticas.py; then
		ok "autoprueba de las reglas"
	else
		mal "autoprueba de las reglas"
	fi
else
	salteo "python3 no encontrado — las reglas estáticas no corrieron"
fi

######################################################################
paso "Pruebas de reglas puras"
######################################################################
if [ "$RAPIDO" = 1 ]; then
	salteo "pruebas de reglas puras (--rapido)"
elif ! command -v python3 >/dev/null 2>&1; then
	salteo "python3 no encontrado"
elif ! buscar luau >/dev/null; then
	salteo "el intérprete 'luau' no está en el PATH — bajalo de github.com/luau-lang/luau/releases"
else
	SALIDA="$(python3 tests/run.py 2>&1)"
	echo "$SALIDA" | tail -3 | sed 's/^/   /'
	if echo "$SALIDA" | grep -q "0 fallas"; then ok "pruebas de reglas puras"; else mal "pruebas de reglas puras"; fi
fi

######################################################################
paso "Documentos generados al día"
######################################################################
if command -v python3 >/dev/null 2>&1 && buscar luau >/dev/null; then
	ANTES="$(git status --porcelain docs/ 2>/dev/null | grep -v 'estado-git.md')"
	python3 tests/matriz.py >/dev/null 2>&1
	python3 tests/inventario.py >/dev/null 2>&1
	# El estado de git se regenera siempre y NO se compara: cambia en cada commit
	# por definición, así que exigir que "no haya cambiado" sería absurdo.
	./tools/estado.sh >/dev/null 2>&1
	DESPUES="$(git status --porcelain docs/ 2>/dev/null | grep -v 'estado-git.md')"
	if [ "$ANTES" = "$DESPUES" ]; then
		ok "docs/npcs-matriz.md y docs/inventario-contenido.md coinciden con las configs"
	else
		mal "los documentos generados quedaron viejos: ya los regeneré, revisá el diff y commiteá"
	fi
else
	salteo "no pude regenerar los documentos (falta python3 o luau)"
fi

######################################################################
printf '\n'
if [ ${#SALTEADOS[@]} -gt 0 ]; then
	printf '\033[33m%s paso(s) salteado(s):\033[0m\n' "${#SALTEADOS[@]}"
	for s in "${SALTEADOS[@]}"; do printf '   — %s\n' "$s"; done
	printf '\n'
fi
if [ "$FALLAS" -eq 0 ]; then
	if [ ${#SALTEADOS[@]} -gt 0 ]; then
		printf '\033[33mSin fallas, pero la verificación quedó incompleta.\033[0m\n'
		exit 0
	fi
	printf '\033[32mTodo verificado.\033[0m\n'
	exit 0
fi
printf '\033[31m%s paso(s) con fallas.\033[0m\n' "$FALLAS"
exit 1
