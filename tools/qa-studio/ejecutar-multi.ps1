# QA multijugador del Paladin en Roblox Studio: servidor local con 5 jugadores.
#
#   powershell -ExecutionPolicy Bypass -File tools\qa-studio\ejecutar-multi.ps1
#
# 1. Arma el place de qa-multi.project.json (marca RaidBloxQA_Multi) y lo abre
#    en Studio.
# 2. Paso a mano, una vez: en ese Studio, Prueba > Start Test Session >
#    Servidor y clientes. Studio solo le pasa el place NUEVO a un servidor
#    local si en esa sesion se lanzo una vez desde el menu; si no, reutiliza
#    la copia de la prueba anterior (lo comprobo la QA del 19/12 con una marca
#    de version). Ese primer servidor se abre sin jugadores y el script lo
#    cierra solo.
# 3. El script levanta el servidor con 5 jugadores (las mismas opciones que usa
#    Studio: -task StartServer -localProjectFile ... -numTestServerPlayersUponStartup).
#    La suite (servidor/QAMulti.server.luau) asigna los roles por nombre:
#    Player1 Paladin, Player2 Chatarrero, Player3 victima, Player4 segundo
#    Paladin, Player5 companero, y escribe cada caso en el log del servidor.
# 4. Espera "[QA] FIN", junta el informe, cierra lo que abrio y borra el place.

param(
    [string]$Salida = "$env:USERPROFILE\raidblox-qa",
    [int]$Jugadores = 5,
    [int]$Timeout = 1500,
    # "Sanador": soporte de Party y resurrecciones concurrentes.
    # "Summoner": el Summoner en PvP (21/12).
    # "Geometra": corre solo la suite multijugador del Geómetra (007 en PvP,
    # 023 Simetría, 027 Ascensión). Sin -Solo: la del Paladín.
    [string]$Solo = "",
    # Sin el paso a mano: copia el place a la copia local que abre el servidor
    # de Studio (%LOCALAPPDATA%\Roblox\server.rbxl) y lo lanza directo. La suite
    # imprime "[QA] VERSION|multi N": con eso se confirma que corrio este place.
    [switch]$SinMenu
)

$ErrorActionPreference = "Stop"
$repo = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$rojo = Join-Path $repo "rojo.exe"
if (-not (Test-Path $rojo)) { $rojo = "rojo" }
New-Item -ItemType Directory -Force $Salida | Out-Null
$place = Join-Path $Salida ("RaidBlox-QA-Multi-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".rbxl")
$proyecto = Join-Path $PSScriptRoot "qa-multi.project.json"
if ($Solo) {
    # Copia del proyecto con el atributo Solo en la marca (sin BOM: Rojo no lo acepta).
    $json = Get-Content $proyecto -Raw | ConvertFrom-Json
    $json.tree.ServerStorage.RaidBloxQA_Multi | Add-Member -NotePropertyName '$attributes' -NotePropertyValue @{ Solo = $Solo } -Force
    $proyecto = Join-Path $PSScriptRoot "qa-multi-solo.project.json"
    [IO.File]::WriteAllText($proyecto, ($json | ConvertTo-Json -Depth 30), (New-Object Text.UTF8Encoding $false))
}
& $rojo build $proyecto -o $place
$rc = $LASTEXITCODE
if ($Solo) { Remove-Item $proyecto -ErrorAction SilentlyContinue }
if ($rc -ne 0) { throw "rojo build fallo" }

$studio = (Get-ItemProperty "HKCU:\Software\Roblox\RobloxStudio" -ErrorAction SilentlyContinue).ContentFolder
$exe = if ($studio) { Join-Path (Split-Path $studio) "RobloxStudioBeta.exe" } else { $null }
if (-not $exe -or -not (Test-Path $exe)) {
    $exe = Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions" -Recurse -Filter RobloxStudioBeta.exe |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
}

$inicio = Get-Date
$antes = @(Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
try {
  if ($SinMenu) {
    Copy-Item $place (Join-Path $env:LOCALAPPDATA "Roblox\server.rbxl") -Force
  } else {
    Start-Process $exe -ArgumentList "`"$place`"" | Out-Null
    Write-Output "En el Studio que se abrio: Prueba > Start Test Session > Servidor y clientes."
    # Espera el servidor que se lanza desde el menu y lo cierra.
    $servidorMenu = $null
    while (-not $servidorMenu -and ((Get-Date) - $inicio).TotalSeconds -lt 600) {
        Start-Sleep 3
        $servidorMenu = Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue |
            Where-Object { $_.MainWindowTitle -like "Servidor*" } | Select-Object -First 1
    }
    if (-not $servidorMenu) { throw "No se lanzo el servidor desde el menu" }
    Start-Sleep 15
    Stop-Process -Id $servidorMenu.Id -Force
    Start-Sleep 3
  }
    $archivo = $place -replace '\\', '/'
    $argumentos = "-creatorId 0 -placeVersion 0 -task StartServer -localProjectFile $archivo -placeId 0 -universeId 0 -port 0 -creatorType 0 -numTestServerPlayersUponStartup $Jugadores -baseUrl https://www.roblox.com -channel production -instanceId StudioServer"
    $lanzado = Get-Date
    Start-Process $exe -WindowStyle Hidden -ArgumentList $argumentos | Out-Null
    $fin = $false
    $logServidor = $null
    while (((Get-Date) - $inicio).TotalSeconds -lt $Timeout -and -not $fin) {
        Start-Sleep 5
        foreach ($l in (Get-ChildItem "$env:LOCALAPPDATA\Roblox\logs" -Filter "*Studio*.log" | Where-Object { $_.CreationTime -ge $lanzado })) {
            if (Select-String -Path $l.FullName -Pattern "\[QA\] (CASO|FIN)" -Quiet) {
                $logServidor = $l
                $fin = Select-String -Path $l.FullName -Pattern "\[QA\] FIN" -Quiet
            }
        }
    }
    $sello = Get-Date -Format "yyyyMMdd-HHmmss"
    $informe = Join-Path $Salida "informe-multi-$sello.txt"
    if ($logServidor) {
        Select-String -Path $logServidor.FullName -Pattern "\[QA\]|\[Autodiagnostico\]|\[RaidBlox\]" |
            ForEach-Object { $l = $_.Line; $i = $l.IndexOf("[FLog"); if ($i -ge 0) { $l.Substring($i) } else { $l } } |
            Set-Content $informe -Encoding UTF8
        Copy-Item $logServidor.FullName (Join-Path $Salida "studio-multi-$sello.log")
    }
    if (-not $fin) { Write-Warning "La suite multijugador no termino en $Timeout s" }
    Write-Output "Informe: $informe"
}
finally {
    Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue |
        Where-Object { $antes -notcontains $_.Id } |
        Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep 2
    Remove-Item $place, "$place.lock" -Force -ErrorAction SilentlyContinue
}
