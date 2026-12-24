# windows\scripts\test.ps1 - los tests del nucleo en Windows, como ./test.sh en macOS: con un NETDECK_HOME temporal
# para que nada escriba en tu carpeta de usuario. Los argumentos van a swift test (por ejemplo --filter SessionTests).
#   powershell.exe -NoProfile -ExecutionPolicy Bypass -File windows/scripts/test.ps1 [--filter ...]
# Sale con el codigo de swift test.

[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false

# Configuracion del toolchain de Swift 6.4.2 en Windows
$base    = Join-Path $env:LOCALAPPDATA 'Programs\Swift'
$toolBin = Join-Path $base 'Toolchains\6.4.2+Asserts\usr\bin'
$rtBin   = Join-Path $base 'Runtimes\6.4.2\usr\bin'
$mapi    = Join-Path $base 'Toolchains\6.4.2+Asserts\usr\lib\swift\pm\ManifestAPI'
$sdk     = Join-Path $base 'Platforms\6.4.2\Windows.platform\Developer\SDKs\Windows.sdk'
$gitWin  = 'C:\Program Files\Git\bin'

foreach ($dir in @($toolBin, $rtBin, $mapi, $sdk)) {
    if (-not (Test-Path $dir)) { Write-Error "No existe: $dir (instalar Swift 6.4.2?)"; exit 1 }
}

$env:PATH    = "$gitWin;$toolBin;$rtBin;$mapi;" + $env:PATH
$env:SDKROOT = $sdk

# Ruta de build fuera de Documents para evitar el bloqueo de Windows Defender Controlled Folder Access
$scratchPath = Join-Path $env:LOCALAPPDATA 'NetDeckBuild'
New-Item -ItemType Directory -Force $scratchPath | Out-Null

$raiz = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$casa = Join-Path $env:TEMP ("netdeck-tests-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $casa | Out-Null
$anterior = $env:NETDECK_HOME
$codigo = 1
try {
    $env:NETDECK_HOME = $casa
    Push-Location $raiz
    $swift = Join-Path $toolBin 'swift.exe'
    # En Windows, `swift test` sin --filter se queda en el runner de XCTest (0 tests). El filtro casa con el nombre entero de
    # cada test («NetDeckCoreTests.Suite/test()/Archivo.swift:línea»): con el del módulo corre todo lo que compila aquí,
    # también las suites nuevas. Lo que no puede correr lo saca el #if de su archivo, con el motivo al lado (lo vigila
    # tools/comprobar_paridad.sh).
    $filtroExtra = if ($args -notcontains '--filter') { @('--filter', 'NetDeckCoreTests') } else { @() }
    # -DOPENSSL_NO_ASM: BoringSSL necesita NASM para ASM en Windows; con este flag usa C puro.
    & $swift test --scratch-path $scratchPath -Xcc -DOPENSSL_NO_ASM @filtroExtra @args
    $codigo = $LASTEXITCODE
} finally {
    Pop-Location
    $env:NETDECK_HOME = $anterior
    Remove-Item -Recurse -Force $casa -ErrorAction SilentlyContinue
}
exit $codigo