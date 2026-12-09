#!/usr/bin/env bash
# Verificación completa del proyecto. Corre local, sin servicios externos.
#
#   ./tools/verificar.sh                        formato, tipos, lint, reglas, pruebas y docs generados
#   ./tools/verificar.sh --formatear            además reescribe los archivos mal formateados
#   ./tools/verificar.sh --rapido               saltea las pruebas puras (el resultado queda INCOMPLETO)
#   ./tools/verificar.sh --exigir-api-completa  el lint con la biblioteca mínima cuenta como INCOMPLETO
#
# Resultado y código de salida:
#   APROBADO    (0)  todos los pasos obligatorios corrieron y pasaron
#   FALLIDO     (1)  algún paso falló (código distinto de cero, salida
#                    inconsistente o hallazgos)
#   INCOMPLETO  (3)  nada falló, pero algún paso no corrió, corrió con una
#                    versión distinta de la fijada en rokit.toml o no dio un
#                    resultado legible. Un paso salteado nunca cuenta como
#                    aprobado.
#   2                opción desconocida
#
# Cada paso se juzga por su código de salida Y por su resumen legible por
# máquina; nunca solo por buscar un texto como «0 fallas».
#
# En Windows se corre desde Git Bash. Las herramientas se buscan en este orden:
# PATH, rokit y ~/tools. Versiones fijadas en rokit.toml (`rokit install`).

set -uo pipefail

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ"

FORMATEAR=0
RAPIDO=0
EXIGIR_API=0
for arg in "$@"; do
	case "$arg" in
		--formatear) FORMATEAR=1 ;;
		--rapido) RAPIDO=1 ;;
		--exigir-api-completa) EXIGIR_API=1 ;;
		-h|--help) sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \?//'; exit 0 ;;
		*) echo "Opción desconocida: $arg (probá --help)"; exit 2 ;;
	esac
done

FALLAS=0
INCOMPLETOS=()
AVISOS=()

paso() { printf '\n\033[1m── %s\033[0m\n' "$1"; }
ok() { printf '   \033[32mok\033[0m %s\n' "$1"; }
mal() { printf '   \033[31m✗\033[0m %s\n' "$1"; FALLAS=$((FALLAS + 1)); }
incompleto() { printf '   \033[33m—\033[0m %s\n' "$1"; INCOMPLETOS+=("$1"); }
aviso() { printf '   \033[33m!\033[0m %s\n' "$1"; AVISOS+=("$1"); }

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

# Versión fijada en rokit.toml para una herramienta (lo que va después de @).
fijada() {
	grep -E "^$1[[:space:]]*=" rokit.toml 2>/dev/null | head -1 | sed -E 's/.*@([^"]+)".*/\1/'
}

# Compara la versión instalada con la fijada. 0 si coincide; si no, marca el
# paso como INCOMPLETO (corre igual, pero su resultado no es el de referencia).
revisar_version() {
	local nombre="$1" cmd="$2" esperada instalada
	esperada="$(fijada "$nombre")"
	if [ -z "$esperada" ]; then
		incompleto "$nombre: no figura en rokit.toml"
		return 1
	fi
	# shellcheck disable=SC2086
	instalada="$($cmd --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
	if [ "$instalada" = "$esperada" ]; then
		ok "$nombre $instalada (la de rokit.toml)"
		return 0
	fi
	incompleto "$nombre ${instalada:-de versión ilegible}, pero rokit.toml fija $esperada"
	return 1
}

######################################################################
paso "Versiones (rokit.toml)"
######################################################################
for herramienta in stylua luau-lsp selene rojo; do
	if CMD="$(buscar "$herramienta")"; then
		revisar_version "$herramienta" "$CMD" || true
	fi
done
if buscar luau >/dev/null; then
	aviso "luau (intérprete de las pruebas puras) no tiene versión fijada en rokit.toml"
fi

######################################################################
paso "Formato (StyLua)"
######################################################################
if STYLUA="$(buscar stylua)"; then
	if [ "$FORMATEAR" = 1 ]; then
		if ! $STYLUA src tests --glob '**/*.luau' --glob '!**/Packages/**' >/dev/null 2>&1; then
			mal "StyLua falló al reformatear"
		fi
	fi
	SALIDA="$($STYLUA --check src tests --glob '**/*.luau' --glob '!**/Packages/**' 2>&1)"
	RC=$?
	if [ "$RC" -eq 0 ] && [ -z "$SALIDA" ]; then
		ok "formato correcto"
	else
		mal "formato: StyLua terminó con código $RC (corré ./tools/verificar.sh --formatear)"
		echo "$SALIDA" | head -20 | sed 's/^/      /'
	fi
else
	incompleto "StyLua no encontrado — instalá con 'rokit install'"
fi

######################################################################
paso "Tipos estrictos (luau-lsp)"
######################################################################
if LSP="$(buscar luau-lsp)"; then
	# El sourcemap le dice a luau-lsp qué instancia es cada archivo. Lo genera
	# Rojo (fuente de verdad del árbol); si no está, el generador propio.
	SOURCEMAP=0
	if ROJO="$(buscar rojo)"; then
		if $ROJO sourcemap default.project.json --output sourcemap.json >/dev/null 2>&1 && [ -s sourcemap.json ]; then
			SOURCEMAP=1
		fi
	fi
	if [ "$SOURCEMAP" = 0 ] && command -v python3 >/dev/null 2>&1; then
		if python3 tools/gensourcemap.py . >/dev/null 2>&1 && [ -s sourcemap.json ]; then SOURCEMAP=1; fi
	fi

	DEFS=""
	if [ -f tools/globalTypes.d.luau ]; then
		DEFS="--definitions=tools/globalTypes.d.luau"
	elif [ -f "$HOME/tools/globalTypes.d.luau" ]; then
		DEFS="--definitions=$HOME/tools/globalTypes.d.luau"
	fi

	if [ "$SOURCEMAP" = 0 ]; then
		incompleto "no pude generar sourcemap.json (falta rojo y python3, o fallaron)"
	elif [ -z "$DEFS" ]; then
		incompleto "falta tools/globalTypes.d.luau (ver tools/README.md)"
	else
		# Solo src: los .spec.luau usan globales que inyecta el arnés.
		ARCHIVOS=$(find src -name '*.luau' -not -path '*Packages*')
		# shellcheck disable=SC2086
		CRUDA="$($LSP analyze $DEFS --sourcemap=sourcemap.json $ARCHIVOS 2>&1)"
		RC=$?
		SALIDA="$(echo "$CRUDA" | grep -E '^(/|src/|tests/)' | sed "s#$RAIZ/##" | sort -u | cut -c1-300)"
		if [ "$RC" -eq 0 ] && [ -z "$SALIDA" ]; then
			ok "0 errores de tipo"
		elif [ -n "$SALIDA" ]; then
			mal "$(echo "$SALIDA" | wc -l | tr -d ' ') problemas de tipo (código $RC)"
			echo "$SALIDA" | head -30 | sed 's/^/      /'
		else
			mal "luau-lsp terminó con código $RC sin informar problemas legibles"
			echo "$CRUDA" | head -10 | sed 's/^/      /'
		fi
	fi
	rm -f sourcemap.json
else
	incompleto "luau-lsp no encontrado — instalá con 'rokit install'"
fi

######################################################################
paso "Lint (selene)"
######################################################################
if SELENE="$(buscar selene)"; then
	# `std = "roblox"` baja el volcado de la API de Roblox la primera vez. Sin
	# red se cae a la biblioteca mínima de tools/: sirve para estilo y
	# variables, pero NO conoce la API de Roblox. Ese resultado se informa
	# aparte (y con --exigir-api-completa cuenta como INCOMPLETO).
	MINIMA=0
	SALIDA="$($SELENE src 2>&1)"
	RC=$?
	if echo "$SALIDA" | grep -q "Could not collect standard library"; then
		MINIMA=1
		TMP="$(mktemp -d)"
		cp -r src "$TMP/" 2>/dev/null
		cp tools/roblox_min.yml "$TMP/"
		printf 'std = "roblox_min"\nexclude = ["src/ServerScriptService/Packages/*"]\n' > "$TMP/selene.toml"
		SALIDA="$( (cd "$TMP" && $SELENE src 2>&1) )"
		RC=$?
		rm -rf "$TMP"
	fi
	ALCANCE="API completa de Roblox"
	if [ "$MINIMA" = 1 ]; then ALCANCE="biblioteca MÍNIMA (sin la API de Roblox)"; fi
	# Se exige el resumen `Results:` y además el código de salida.
	if echo "$SALIDA" | grep -q '^Results:'; then
		CUENTAS="$(echo "$SALIDA" | grep -A3 '^Results:' | grep -oE '^[0-9]+' | tr '\n' '+' )0"
		if [ "$((CUENTAS))" -eq 0 ] && [ "$RC" -eq 0 ]; then
			ok "0 errores, 0 warnings, 0 errores de parseo — $ALCANCE"
		elif [ "$((CUENTAS))" -eq 0 ]; then
			mal "selene terminó con código $RC aunque el resumen dice 0"
		else
			mal "selene encontró $((CUENTAS)) problema(s) — $ALCANCE"
			echo "$SALIDA" | grep -vE '^(Results:|[0-9]+ (errors|warnings|parse errors))$' | head -30 | sed 's/^/      /'
		fi
	else
		mal "selene no terminó bien (código $RC, sin resumen)"
		echo "$SALIDA" | head -10 | sed 's/^/      /'
	fi
	if [ "$MINIMA" = 1 ]; then
		if [ "$EXIGIR_API" = 1 ]; then
			incompleto "lint sin la API completa de Roblox (--exigir-api-completa)"
		else
			aviso "lint con biblioteca mínima: no revisó usos de la API de Roblox"
		fi
	fi
else
	incompleto "selene no encontrado — instalá con 'rokit install'"
fi

# Lee `CLAVE=numero` de una línea RESULTADO_*. Imprime el número o nada.
campo() { echo "$1" | grep -oE "(^| )$2=[0-9]+" | head -1 | cut -d= -f2; }

######################################################################
paso "Reglas estáticas (no necesitan luau)"
######################################################################
if command -v python3 >/dev/null 2>&1; then
	SALIDA="$(python3 tests/estaticas.py 2>&1)"
	RC=$?
	echo "$SALIDA" | grep -vE '^(ok |RESULTADO_)' | sed 's/^/   /'
	LINEA="$(echo "$SALIDA" | grep '^RESULTADO_ESTATICAS' | tail -1)"
	REGLAS="$(campo "$LINEA" reglas)"
	FAL="$(campo "$LINEA" fallas)"
	if [ "$RC" -eq 0 ] && [ -n "$REGLAS" ] && [ "$REGLAS" -gt 0 ] && [ "$FAL" = "0" ]; then
		ok "reglas estáticas ($REGLAS reglas)"
	else
		mal "reglas estáticas (código $RC, ${REGLAS:-?} reglas, ${FAL:-?} fallas)"
	fi
	# Las reglas se prueban a sí mismas contra casos que deben fallar.
	SALIDA="$(python3 tests/autoprueba_estaticas.py 2>&1)"
	RC=$?
	if [ "$RC" -eq 0 ] && echo "$SALIDA" | grep -q '^ok autoprueba'; then
		ok "autoprueba de las reglas"
	else
		mal "autoprueba de las reglas (código $RC)"
		echo "$SALIDA" | head -10 | sed 's/^/      /'
	fi
	# El verificador también se prueba a sí mismo: simula la falla de cada
	# comando y exige el resultado correcto.
	SALIDA="$(python3 tests/autoprueba_verificar.py 2>&1)"
	RC=$?
	LINEA="$(echo "$SALIDA" | grep '^RESULTADO_AUTOPRUEBA_VERIFICADOR' | tail -1)"
	CASOS="$(campo "$LINEA" casos)"
	FAL="$(campo "$LINEA" fallas)"
	if [ "$RC" -eq 0 ] && [ -n "$CASOS" ] && [ "$CASOS" -gt 0 ] && [ "$FAL" = "0" ]; then
		ok "autoprueba del verificador ($CASOS casos)"
	else
		mal "autoprueba del verificador (código $RC, ${CASOS:-?} casos, ${FAL:-?} fallas)"
		echo "$SALIDA" | grep -v '^ok ' | head -20 | sed 's/^/      /'
	fi
else
	incompleto "python3 no encontrado — las reglas estáticas no corrieron"
fi

######################################################################
paso "Pruebas de reglas puras"
######################################################################
if [ "$RAPIDO" = 1 ]; then
	incompleto "pruebas de reglas puras salteadas (--rapido)"
elif ! command -v python3 >/dev/null 2>&1; then
	incompleto "python3 no encontrado — las pruebas puras no corrieron"
elif ! buscar luau >/dev/null; then
	incompleto "el intérprete 'luau' no está en el PATH — bajalo de github.com/luau-lang/luau/releases"
else
	SALIDA="$(python3 tests/run.py 2>&1)"
	RC=$?
	echo "$SALIDA" | grep -E '^(FALLA|VACIO)' | head -20 | sed 's/^/   /'
	LINEA="$(echo "$SALIDA" | grep '^RESULTADO_PRUEBAS' | tail -1)"
	TOTAL="$(campo "$LINEA" pruebas)"
	FAL="$(campo "$LINEA" fallas)"
	VAC="$(campo "$LINEA" vacios)"
	ARCH="$(campo "$LINEA" archivos)"
	if [ -z "$LINEA" ]; then
		mal "pruebas puras: sin resumen legible (código $RC)"
		echo "$SALIDA" | tail -5 | sed 's/^/      /'
	elif [ "$RC" -eq 0 ] && [ "$TOTAL" -gt 0 ] && [ "$FAL" = "0" ] && [ "$VAC" = "0" ]; then
		ok "pruebas de reglas puras: $TOTAL pruebas en $ARCH archivos, 0 fallas"
	else
		mal "pruebas de reglas puras: $TOTAL pruebas, $FAL fallas, $VAC archivos sin pruebas (código $RC)"
	fi
fi

######################################################################
paso "Documentos generados al día"
######################################################################
if command -v python3 >/dev/null 2>&1 && buscar luau >/dev/null; then
	ANTES="$(git status --porcelain docs/ 2>/dev/null | grep -v 'estado-git.md')"
	GEN=0
	python3 tests/matriz.py >/dev/null 2>&1 || { mal "tests/matriz.py terminó con error"; GEN=1; }
	python3 tests/inventario.py >/dev/null 2>&1 || { mal "tests/inventario.py terminó con error"; GEN=1; }
	# El estado de git se regenera siempre y NO se compara: cambia en cada commit.
	./tools/estado.sh >/dev/null 2>&1 || { mal "tools/estado.sh terminó con error"; GEN=1; }
	DESPUES="$(git status --porcelain docs/ 2>/dev/null | grep -v 'estado-git.md')"
	if [ "$GEN" = 1 ]; then
		:
	elif [ "$ANTES" = "$DESPUES" ]; then
		ok "docs/npcs-matriz.md y docs/inventario-contenido.md coinciden con las configs"
	else
		mal "los documentos generados quedaron viejos: ya los regeneré, revisá el diff y commiteá"
	fi
else
	incompleto "no pude regenerar los documentos (falta python3 o luau)"
fi

######################################################################
printf '\n'
if [ ${#AVISOS[@]} -gt 0 ]; then
	printf '\033[33mAvisos (no cambian el resultado):\033[0m\n'
	for s in "${AVISOS[@]}"; do printf '   ! %s\n' "$s"; done
	printf '\n'
fi
if [ ${#INCOMPLETOS[@]} -gt 0 ]; then
	printf '\033[33m%s paso(s) sin resultado de referencia:\033[0m\n' "${#INCOMPLETOS[@]}"
	for s in "${INCOMPLETOS[@]}"; do printf '   — %s\n' "$s"; done
	printf '\n'
fi
if [ "$FALLAS" -gt 0 ]; then
	printf '\033[31mRESULTADO: FALLIDO (%s paso(s) con fallas)\033[0m\n' "$FALLAS"
	exit 1
fi
if [ ${#INCOMPLETOS[@]} -gt 0 ]; then
	printf '\033[33mRESULTADO: INCOMPLETO (sin fallas, pero no se verificó todo)\033[0m\n'
	exit 3
fi
printf '\033[32mRESULTADO: APROBADO\033[0m\n'
exit 0
