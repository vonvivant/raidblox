--!strict
-- Íconos del Profeta en píxeles (generado por tools/iconos/embeber.py).
-- Cada valor: base64 de [n-1][paleta RGBA n*4][4096 índices], 64x64.
local partes: { { [string]: string } } = {
	require(script.Parte1) :: { [string]: string },
	require(script.Parte2) :: { [string]: string },
	require(script.Parte3) :: { [string]: string },
	require(script.Parte4) :: { [string]: string },
}
local datos: { [string]: string } = {}
for _, parte in partes do
	for id, v in parte do
		datos[id] = v
	end
end
return datos
