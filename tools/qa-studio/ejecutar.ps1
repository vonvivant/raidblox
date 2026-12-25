# QA del Paladín en Roblox Studio, sin clics (Windows, PowerShell).
#
#   powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar.ps1
#
# 1. Arma con Rojo un place de QA aparte (qa.project.json): el juego entero
#    más la suite de servidor, el cliente de QA y la marca RaidBloxQA_Auto.
# 2. Instala por un rato el plugin local RaidBloxQA.lua.
# 3. Abre Studio con ese place; el plugin lanza el modo Play con
#    StudioTestService y la suite escribe cada caso en el log de Studio.
# 4. Junta las líneas "[QA] ..." del log en un informe, cierra ese Studio y
#    quita el plugin.
#
# No toca el place publicado, ni tus mapas, ni ningún DataStore real: un place
# sin publicar usa datos en memoria.

param(
    [string]$Salida = "$env:USERPROFILE\raidblox-qa",
    [int]$Timeout = 1200,
    # "Facciones": corre solo el bloque de facciones (equipos, bando, Guerra).
    # "Geometra": corre solo el bloque del Geómetra (30 técnicas, construcción
    # rápida, arma, limpieza, panel).
    # "Ventanas": corre solo el bloque del gestor de ventanas.
    # "Sanador": prueba remotes, curas y protección contra daño letal.
    [string]$Solo = "",
    # Abre Studio con la ventana a la vista (si no, no dibuja el 3D): para
    # mirar efectos visuales, por ejemplo -Solo VfxMago:FIRE:lento -Visible.
    [switch]$Visible
)

$ErrorActionPreference = "Stop"
$repo = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$rojo = Join-Path $repo "rojo.exe"
if (-not (Test-Path $rojo)) { $rojo = "rojo" }
New-Item -ItemType Directory -Force $Salida | Out-Null
$place = Join-Path $Salida "RaidBlox-QA-Paladin.rbxl"

$proyecto = Join-Path $PSScriptRoot "qa.project.json"
if ($Solo) {
    # Copia del proyecto con el atributo Solo en la marca (sin BOM: Rojo no lo acepta).
    $json = Get-Content $proyecto -Raw | ConvertFrom-Json
    $json.tree.ServerStorage.RaidBloxQA_Auto | Add-Member -NotePropertyName '$attributes' -NotePropertyValue @{ Solo = $Solo } -Force
    $proyecto = Join-Path $PSScriptRoot "qa-solo.project.json"
    [IO.File]::WriteAllText($proyecto, ($json | ConvertTo-Json -Depth 30), (New-Object Text.UTF8Encoding $false))
}
& $rojo build $proyecto -o $place
$rc = $LASTEXITCODE
if ($Solo) { Remove-Item $proyecto -ErrorAction SilentlyContinue }
if ($rc -ne 0) { throw "rojo build fallo" }

$plugins = Join-Path $env:LOCALAPPDATA "Roblox\Plugins"
New-Item -ItemType Directory -Force $plugins | Out-Null
$plugin = Join-Path $plugins "RaidBloxQA.lua"
Copy-Item (Join-Path $PSScriptRoot "plugin\RaidBloxQA.lua") $plugin -Force

$studio = (Get-ItemProperty "HKCU:\Software\Roblox\RobloxStudio" -ErrorAction SilentlyContinue).ContentFolder
$exe = if ($studio) { Join-Path (Split-Path $studio) "RobloxStudioBeta.exe" } else { $null }
if (-not $exe -or -not (Test-Path $exe)) {
    $exe = Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions" -Recurse -Filter RobloxStudioBeta.exe |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
}

try {
    $inicio = Get-Date
    $estilo = if ($Visible) { "Maximized" } else { "Hidden" }
    $proc = Start-Process $exe -WindowStyle $estilo -ArgumentList "`"$place`"" -PassThru
    $log = $null
    $fin = $false
    while (((Get-Date) - $inicio).TotalSeconds -lt $Timeout -and -not $fin) {
        Start-Sleep 5
        $log = Get-ChildItem "$env:LOCALAPPDATA\Roblox\logs" -Filter "*Studio*.log" |
            Where-Object { $_.LastWriteTime -ge $inicio } |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($log) { $fin = Select-String -Path $log.FullName -Pattern "\[QA\] FIN" -Quiet }
    }
    $sello = Get-Date -Format "yyyyMMdd-HHmmss"
    $informe = Join-Path $Salida "informe-paladin-$sello.txt"
    if ($log) {
        Select-String -Path $log.FullName -Pattern "\[QA\]|\[Autodiagnostico\]|\[RaidBlox\]|Error|Stack" |
            ForEach-Object { $l = $_.Line; $i = $l.IndexOf("[FLog"); if ($i -ge 0) { $l.Substring($i) } else { $l } } |
            Set-Content $informe -Encoding UTF8
        Copy-Item $log.FullName (Join-Path $Salida "studio-$sello.log")
    }
    if (-not $fin) { Write-Warning "La suite no termino en $Timeout s" }
    Write-Output "Informe: $informe"
}
finally {
    if ($proc -and -not $proc.HasExited) { Stop-Process -Id $proc.Id -Force }
    Remove-Item $plugin -Force -ErrorAction SilentlyContinue
}
