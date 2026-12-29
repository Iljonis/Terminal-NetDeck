# La demo de Windows: los mismos casos, con los mismos nombres, que tools/verificar_demo.sh en el Mac. Abre la app con los
# datos de ejemplo (tools/demo en una carpeta temporal), la deja en cada pantalla, comprueba lo que se puede comprobar y
# guarda una captura por caso. Lo que Windows no tiene sale como «NO EXISTE», con el motivo: no se da por bueno.
# Lo usa windows-release.yml (job «probar-interfaz»), sólo en un Windows desechable (usa el raton, el teclado y el
# portapapeles).
#
# Uso: powershell.exe -NoProfile -ExecutionPolicy Bypass -File windows/scripts/verificar-demo.ps1 -Exe <NetDeckWindows.exe>
#        -Demo tools/demo -Salida <carpeta> [-Solo 'explorador|tuneles']
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string]$Demo,
    [Parameter(Mandatory = $true)][string]$Salida,
    [string]$Solo = ''
)
$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $Exe)) { throw "No esta $Exe" }
$Demo = (Resolve-Path -LiteralPath $Demo).Path
New-Item -ItemType Directory -Force $Salida | Out-Null
$Salida = (Resolve-Path -LiteralPath $Salida).Path
. (Join-Path $PSScriptRoot 'interfaz-comun.ps1')
$script:sinNumero = $true

Add-Type -Namespace NetDeck -Name Raton -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, uint d, System.UIntPtr e);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern void keybd_event(byte tecla, byte s, uint f, System.UIntPtr e);
[System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] public static extern bool LeerAjuste(uint que, uint n, ref int valor, uint f);
[System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SystemParametersInfoW")] public static extern bool PonerAjuste(uint que, uint n, System.IntPtr valor, uint f);
'@

# sftp-server sin ssh ni red: el de Windows y, si no esta, el que trae Git
$sftp = @("$env:WINDIR\System32\OpenSSH\sftp-server.exe", "$env:ProgramFiles\OpenSSH\sftp-server.exe",
          "$env:ProgramFiles\Git\usr\lib\ssh\sftp-server.exe") | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
Write-Host "sftp-server: $(if ($sftp) { $sftp } else { 'NO HAY' })"

# ---------- piezas ----------

function Tecla([byte]$tecla) {
    [NetDeck.Raton]::keybd_event($tecla, 0, 0, [UIntPtr]::Zero); [NetDeck.Raton]::keybd_event($tecla, 0, 2, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 700
}

# (movimiento como entrada real, en coordenadas absolutas 0-65535: con SetCursorPos solo, WinUI no siempre se entera)
function Mover([double]$x, [double]$y) {
    $zona = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    [NetDeck.Raton]::mouse_event(0x8001, [int][Math]::Round($x * 65535 / ($zona.Width - 1)), [int][Math]::Round($y * 65535 / ($zona.Height - 1)), 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 80
}
function Boton-Raton([uint32]$que) { [NetDeck.Raton]::mouse_event($que, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 80 }

function Clic([double]$x, [double]$y, [switch]$Derecho) {
    Mover $x $y
    if ($Derecho) { Boton-Raton 0x0008; Boton-Raton 0x0010 } else { Boton-Raton 0x0002; Boton-Raton 0x0004 }
    Start-Sleep -Milliseconds 700
}

function Arrastrar([double]$x1, [double]$y1, [double]$x2, [double]$y2, [switch]$ConAlt) {
    Mover $x1 $y1
    if ($ConAlt) { [NetDeck.Raton]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero) }
    Boton-Raton 0x0002
    foreach ($i in 1..12) { Mover ($x1 + ($x2 - $x1) * $i / 12) ($y1 + ($y2 - $y1) * $i / 12) }
    Boton-Raton 0x0004
    if ($ConAlt) { [NetDeck.Raton]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero) }
    Start-Sleep -Milliseconds 700
}

function Centro($e) { $r = $e.Current.BoundingRectangle; return @(($r.X + $r.Width / 2), ($r.Y + $r.Height / 2)) }

function Todo-Visible { return @(Todos ([System.Windows.Automation.Condition]::TrueCondition) | Where-Object { -not $_.Current.IsOffscreen }) }

# La ventana de la app, suelta y con ese ancho (en vez de a toda la pantalla)
function Encoger([double]$ancho) {
    $ventana = Ventanas-App | Where-Object { $_.Current.Name -eq 'Terminal NetDeck' } | Select-Object -First 1
    $ventana.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Normal)
    Start-Sleep -Seconds 1
    $mover = $ventana.GetCurrentPattern([System.Windows.Automation.TransformPattern]::Pattern)
    $mover.Resize($ancho, 700)
    $mover.Move(60, 40)
    Start-Sleep -Seconds 1
}

# Cuantos de los controles a la vista se llaman o se identifican como el patron
function Contar([string]$patron) {
    return @(Todo-Visible | Where-Object { $_.Current.AutomationId -like $patron -or $_.Current.Name -like $patron }).Count
}

function Esperar([string[]]$patrones, [int]$segundos = 12) {
    $limite = (Get-Date).AddSeconds($segundos)
    do {
        $visibles = Todo-Visible
        $faltan = @($patrones | Where-Object { $p = $_; -not ($visibles | Where-Object { $_.Current.AutomationId -like $p -or $_.Current.Name -like $p } | Select-Object -First 1) })
        if (!$faltan.Count) { return @() }
        Start-Sleep -Milliseconds 500
    } while ((Get-Date) -lt $limite)
    return $faltan
}

# Clic derecho en un control y comprueba que sale un menu (con la opcion, si se pide)
function Probar-Menu($e, [string]$opcion = '') {
    if (!$e) { Comprobar $false "$($script:caso): no esta donde hacer el clic derecho"; return }
    $c = Centro $e
    Clic $c[0] $c[1] -Derecho
    # (en una pantalla pequena el menu tarda en aparecer: hasta 5 s)
    $limite = (Get-Date).AddSeconds(5)
    do { $items = @(Elementos-Menu); if ($items.Count) { break }; Start-Sleep -Milliseconds 300 } while ((Get-Date) -lt $limite)
    Comprobar ($items.Count -ge 1) "$($script:caso): el clic derecho abre un menu ($($items.Count) opciones)"
    if ($opcion) { Comprobar ([bool]($items | Where-Object { $_.Current.Name -like $opcion })) "$($script:caso): el menu tiene «$opcion»" }
}

# Arrastrar una fila es el arrastre de Windows (OLE): varios pasos y una parada antes de soltar
function Arrastrar-Fila($de, $a) {
    $p = Centro $de; $q = Centro $a
    Mover $p[0] $p[1]
    Boton-Raton 0x0002
    foreach ($i in 1..16) { Mover ($p[0] + ($q[0] - $p[0]) * $i / 16) ($p[1] + ($q[1] - $p[1]) * $i / 16) }
    Mover ($q[0] + 4) $q[1]
    Start-Sleep -Milliseconds 600
    Mover $q[0] $q[1]
    Start-Sleep -Milliseconds 400
    Boton-Raton 0x0004
    Start-Sleep -Milliseconds 900
}

function Doble-Clic($e) {
    $p = Centro $e
    Mover $p[0] $p[1]
    foreach ($i in 1..2) { Boton-Raton 0x0002; Boton-Raton 0x0004 }
    Start-Sleep -Milliseconds 900
}

# Pulsa en un control y no suelta hasta que se cumple la condicion (una conexion que termina, un tunel que falla)
function Clic-Mientras($e, [scriptblock]$condicion, [string]$que, [int]$segundos = 15) {
    $p = Centro $e
    Mover $p[0] $p[1]
    $limite = (Get-Date).AddSeconds($segundos)
    Boton-Raton 0x0002
    try {
        do { Start-Sleep -Milliseconds 200; $listo = [bool](& $condicion) } while (!$listo -and (Get-Date) -lt $limite)
    } finally { Boton-Raton 0x0004 }
    Start-Sleep -Milliseconds 900
    Comprobar $listo "$($script:caso): $que con el raton pulsado"
}

# El fondo de una fila: el punto de su borde izquierdo, donde no hay letra
function Color-Fila($e) {
    $r = $e.Current.BoundingRectangle
    $punto = New-Object System.Drawing.Bitmap 1, 1
    $g = [System.Drawing.Graphics]::FromImage($punto)
    $g.CopyFromScreen([int]($r.X + 3), [int]($r.Y + $r.Height / 2), 0, 0, $punto.Size)
    $g.Dispose()
    return $punto.GetPixel(0, 0).Name
}

# Lo elegido conserva su color con el raton encima, como en el Mac (deja el raton ahi, para la captura)
function Comprobar-Elegida([string]$id) {
    $e = Buscar $id
    Mover 5 5
    Start-Sleep -Milliseconds 400
    $sin = Color-Fila $e
    $p = Centro $e
    Mover $p[0] $p[1]
    Start-Sleep -Milliseconds 400
    $con = Color-Fila $e
    Comprobar ($sin -eq $con) "$($script:caso): la fila elegida no cambia de color con el raton encima ($sin, $con)"
}

function Esperar-Archivo([string]$ruta, [int]$segundos = 12) {
    $limite = (Get-Date).AddSeconds($segundos)
    while (!(Test-Path -LiteralPath $ruta) -and (Get-Date) -lt $limite) { Start-Sleep -Milliseconds 300 }
    return (Test-Path -LiteralPath $ruta)
}

# Las pestanas, de izquierda a derecha (los botones de la barra de arriba que se llaman como una pestana)
function Pestanas([double]$arriba = 0) {
    $c = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
    # (la barra se rehace al abrir, elegir o cerrar una pestaña: los botones nuevos tardan un instante en tener sitio)
    for ($i = 0; $i -lt 10; $i++) {
        $p = @(Todos $c | Where-Object { ($_.Current.BoundingRectangle.IsEmpty -or $_.Current.BoundingRectangle.Y -lt ($arriba + 70)) -and -not $_.Current.AutomationId -and $_.Current.Name -match '^(core|bastion|olt|sw|fw|rr|pe|Terminal)' } |
               Sort-Object { $_.Current.BoundingRectangle.X })
        if ($p.Count) { return $p }
        Start-Sleep -Milliseconds 200
    }
    return @()
}

# La salida de ejemplo en el terminal y su resaltado, como las comprueba la demo del Mac
function Comprobar-Muestra([string]$base) {
    $texto = if (Test-Path "$base.txt.muestra") { Get-Content "$base.txt.muestra" -Raw -Encoding UTF8 } else { '' }
    foreach ($t in 'GigabitEthernet0/0/0', 'file-fl.cfg', 'fi fl ffi ffl', 'configuraci') {
        Comprobar ($texto.Contains($t)) "$($script:caso): el terminal muestra «$t»"
    }
    $salida = if (Test-Path "$base.resaltado.txt") { Get-Content "$base.resaltado.txt" -Raw -Encoding UTF8 } else { '' }
    $color = { param($palabra)
        foreach ($linea in $salida -split "`n") {
            $m = [regex]::Match($linea, "((?:\x1b\[[0-9;]*m)+)$([regex]::Escape($palabra))(?![\w.])")
            if ($m.Success) { return $m.Groups[1].Value }
        }
        return $null
    }
    $up = & $color 'up'; $down = & $color 'down'; $ip = & $color '192.0.2.11'
    Comprobar ($up -and $down -and $up -ne $down) "$($script:caso): up y down resaltados y distintos"
    Comprobar ([bool]$ip) "$($script:caso): la IP 192.0.2.11 resaltada"
}

# Doble clic en mitad de una IPv6 de la salida: sale entera (WordSelection) y, con «copiar al seleccionar», al portapapeles
function Comprobar-Palabra([string]$base) {
    $palabra = '2001:db8::1/64'
    $lineas = @(Get-Content -Encoding UTF8 (Join-Path $Demo 'salida.txt'))
    $fila = 0
    while ($fila -lt $lineas.Count -and -not $lineas[$fila].Contains($palabra)) { $fila++ }
    if ($fila -ge $lineas.Count) { Comprobar $false "$($script:caso): salida.txt no lleva $palabra"; return }
    $columna = $lineas[$fila].IndexOf($palabra) + 6
    $celda = (Get-Content "$base.celda.txt" -Raw).Trim().Split(' ') | ForEach-Object { [double]::Parse($_, [Globalization.CultureInfo]::InvariantCulture) }
    $r = (Buscar 'PantallaTerminal').Current.BoundingRectangle
    Set-Clipboard ' '
    Mover ($r.X + ($columna + 0.5) * $celda[0]) ($r.Y + ($fila + 0.5) * $celda[1])
    foreach ($i in 1..2) { Boton-Raton 0x0002; Boton-Raton 0x0004 }
    Start-Sleep -Seconds 1
    $copiado = "$(Get-Clipboard -Raw)".Trim()
    Comprobar ($copiado -ceq $palabra) "$($script:caso): el doble clic elige la direccion entera («$copiado»)"
}

# El texto que parpadea (SGR 5) se ve y se oculta; sin las animaciones de Windows, se queda a la vista, como en el Mac con
# «Reducir movimiento». (El Windows de GitHub las trae apagadas: se ponen y se dejan como estaban.)
function Comprobar-Parpadeo([string]$base) {
    $fila = 0
    foreach ($linea in Get-Content -Encoding UTF8 (Join-Path $Demo 'salida.txt')) { if ($linea.Contains('parpadeo')) { break }; $fila++ }
    $celda = (Get-Content "$base.celda.txt" -Raw).Trim().Split(' ') | ForEach-Object { [double]::Parse($_, [Globalization.CultureInfo]::InvariantCulture) }
    $r = (Buscar 'PantallaTerminal').Current.BoundingRectangle
    $foto = New-Object System.Drawing.Bitmap ([int](8 * $celda[0])), ([int]$celda[1])
    $distintas = {
        $vistas = @{}
        foreach ($i in 1..12) {
            $g = [System.Drawing.Graphics]::FromImage($foto)
            $g.CopyFromScreen([int]$r.X, [int]($r.Y + $fila * $celda[1]), 0, 0, $foto.Size)
            $g.Dispose()
            $bytes = New-Object System.IO.MemoryStream
            $foto.Save($bytes, [System.Drawing.Imaging.ImageFormat]::Png)
            $vistas[[Convert]::ToBase64String($bytes.ToArray())] = $true
            Start-Sleep -Milliseconds 250
        }
        $vistas.Count
    }
    $antes = 0
    [void][NetDeck.Raton]::LeerAjuste(0x1042, 0, [ref]$antes, 0)
    try {
        [void][NetDeck.Raton]::PonerAjuste(0x1043, 0, [IntPtr]1, 2)
        Start-Sleep -Seconds 1
        $con = & $distintas
        [void][NetDeck.Raton]::PonerAjuste(0x1043, 0, [IntPtr]0, 2)
        Start-Sleep -Seconds 1
        $sin = & $distintas
    } finally { [void][NetDeck.Raton]::PonerAjuste(0x1043, 0, [IntPtr]$antes, 2) }
    Comprobar ($con -ge 2) "$($script:caso): el texto que parpadea se ve y se oculta ($con imagenes distintas)"
    Comprobar ($sin -eq 1) "$($script:caso): y sin animaciones se queda fijo ($sin)"
}

function Preparar-Casa {
    $casa = Join-Path $env:TEMP ('netdeck-demo-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
    New-Item -ItemType Directory -Force $casa | Out-Null
    Copy-Item -Recurse -Force (Join-Path $Demo '*') $casa
    # (carpeta de ejemplo del explorador, la misma que crea la demo del Mac)
    $f = Join-Path $casa 'ficheros'
    New-Item -ItemType Directory -Force "$f\backups", "$f\firmware" | Out-Null
    foreach ($i in 1..30) { $n = '{0:00}' -f $i; Set-Content -Encoding Ascii "$f\sw-acceso-$n.cfg" "hostname sw-$n`n!" }
    Set-Content -Encoding Ascii "$f\backups\core-01-2026-10-14.cfg" 'backup'
    [IO.File]::WriteAllBytes("$f\firmware\ios-xe-17.12.bin", (New-Object byte[] (512 * 1024)))
    return $casa
}

# ---------- un caso ----------

function Caso {
    param([string]$nombre, [string]$idioma, [string]$tema, [string]$accion, [string[]]$esperar = @(), [scriptblock]$pasos = $null,
          [string]$filtro = '', [string]$ocultos = '', [string]$sub = '', [string]$errorEsperado = '', [switch]$seCierra)
    if ($Solo -and $nombre -notmatch $Solo) { return }
    $script:caso = $nombre
    Write-Host "---- $nombre"
    $antes = $script:fallos.Count
    $casa = Preparar-Casa
    $base = Join-Path $casa 'captura'
    $env:NETDECK_HOME = $casa
    $env:NETDECK_DESKTOP_DEMO = '1'
    $env:NETDECK_SNAPSHOT = $base
    $env:NETDECK_SNAPSHOT_ACTION = $accion
    $env:NETDECK_DEMO_TEMA = $tema
    $env:NETDECK_DEMO_FILTRO = $filtro
    $env:NETDECK_DEMO_OCULTOS = $ocultos
    $env:NETDECK_SFTP_SERVER = $sftp
    $env:NETDECK_SFTP_DIR = ((Join-Path $casa 'ficheros') + $(if ($sub) { "\$sub" })).Replace('\', '/')
    try {
        Abrir-App $idioma
        Start-Sleep -Seconds 3
        # (lo que escribe la app para comprobarlo, apartado antes de que la captura use el mismo nombre)
        if (Test-Path "$base.txt") { Move-Item -Force "$base.txt" "$base.txt.muestra" }
        if ($esperar.Count) {
            $faltan = @(Esperar $esperar)
            Comprobar (!$faltan.Count) "$($nombre): estan $($esperar -join ', ')$(if ($faltan.Count) { " (faltan: $($faltan -join ', '))" })"
        }
        if ($pasos) { & $pasos $base }
        Guardar-Paso $nombre
        $script:app.Refresh()
        if (!$seCierra) {
            Comprobar (-not $script:app.HasExited) "$($nombre): la app sigue abierta"
            $aviso = Buscar 'EstadoTerminal' 0
            $texto = if ($aviso) { $aviso.Current.Name } else { '' }
            if ($errorEsperado) { Comprobar ($texto -like $errorEsperado) "$($nombre): sale el aviso esperado («$texto»)" }
            elseif ($texto -like '✗*') { Comprobar $false "$($nombre): sale un error: $texto" }
        }
    } catch {
        Guardar-Paso "$nombre-error"
        Comprobar $false "$($nombre): $($_.Exception.Message)"
    } finally {
        Cerrar-App
        if ($script:fallos.Count -gt $antes) {
            Get-ChildItem $casa -Recurse -File -Filter 'error.log' -ErrorAction SilentlyContinue |
                ForEach-Object { Copy-Item $_.FullName (Join-Path $Salida "$nombre-error.log") -Force }
        }
        Remove-Item -Recurse -Force $casa -ErrorAction SilentlyContinue
    }
    $script:resultados += [pscustomobject]@{ Caso = $nombre; Resultado = $(if ($script:fallos.Count -gt $antes) { 'FALLA' } else { 'BIEN' }); Nota = '' }
}

function No-Existe([string]$nombre, [string]$motivo) {
    if ($Solo -and $nombre -notmatch $Solo) { return }
    Write-Host "NO EXISTE  $($nombre): $motivo"
    $script:resultados += [pscustomobject]@{ Caso = $nombre; Resultado = 'NO EXISTE'; Nota = $motivo }
}

$script:resultados = @()

# ---------- pestanas: clic, cerrar y arrastrar (la bateria del Mac, en corto) ----------
$bateria = {
    $antes = Pestanas
    Comprobar ($antes.Count -ge 6) "$($script:caso): se ven las pestanas ($($antes.Count))"
    $tercera = $antes[2].Current.Name
    $c = Centro $antes[2]; Clic $c[0] $c[1]
    $x = Buscar 'CerrarPestana' 3
    Comprobar ($x -and $x.Current.Name -eq "Cerrar «$tercera»") "$($script:caso): un clic elige la pestana «$tercera»"
    $ahora = Pestanas
    $a = Centro $ahora[1]; $b = Centro $ahora[4]
    $movida = $ahora[1].Current.Name
    Arrastrar $a[0] $a[1] $b[0] $b[1]
    $orden = @(Pestanas | ForEach-Object { $_.Current.Name })
    Comprobar ($orden[1] -ne $movida) "$($script:caso): arrastrar cambia el orden («$movida» ya no es la segunda)"
    $cuantas = (Pestanas).Count
    $x = Buscar 'CerrarPestana' 3
    if ($x) { $p = Centro $x; Clic $p[0] $p[1] }
    Comprobar ((Pestanas).Count -lt $cuantas) "$($script:caso): la cruz cierra la pestana"
    $cuantas = (Pestanas).Count
    Pulsar 'NuevaLocal'
    Comprobar ((Pestanas).Count -gt $cuantas) "$($script:caso): el boton de terminal local abre otra pestana"
    # (al conectar, «Recientes» crece y empuja la lista una fila: el segundo clic del doble clic cae en core-01)
    $cuantas = (Pestanas).Count
    $p = Centro (Buscar 'Sesion_bastion'); Clic $p[0] $p[1]
    Start-Sleep -Seconds 1
    Comprobar ((Pestanas).Count -eq $cuantas + 1) "$($script:caso): un clic en una sesion de la lista la abre"
    Comprobar ((Contar 'Sesion_bastion') -eq 2) "$($script:caso): y la apunta en «Recientes»"
    Doble-Clic (Buscar 'Sesion_core-02')
    Start-Sleep -Seconds 1
    Comprobar ((Pestanas).Count -eq $cuantas + 2) "$($script:caso): un doble clic en una sesion abre solo esa"
}
# (al terminar una conexion, Windows rehacia la barra y la lista: el boton pulsado era otro al soltar y el clic se perdia)
$mientrasTermina = {
    # (las conexiones de la demo caducan a los 8 s)
    $terminada = { (Pestanas)[-1].Current.HelpText -like 'cerrada*' }
    $segunda = (Pestanas)[1]
    $nombre = $segunda.Current.Name
    Clic-Mientras $segunda $terminada 'termina una conexion'
    $x = Buscar 'CerrarPestana' 3
    Comprobar ($x -and $x.Current.Name -eq "Cerrar «$nombre»") "$($script:caso): y el clic elige la pestana «$nombre»"
    $p = Centro (Buscar 'Sesion_olt-01'); Clic $p[0] $p[1]
    Start-Sleep -Seconds 1
    $cuantas = (Pestanas).Count
    Clic-Mientras (Buscar 'Sesion_core-02') $terminada 'termina otra'
    Comprobar ((Pestanas).Count -eq $cuantas + 1) "$($script:caso): y el clic abre la sesion"
}
Caso 'pestanas-interaccion' 'es' 'neo-tokyo' 'pestañas:6' -pasos { & $bateria; & $mientrasTermina }
Caso 'pestanas-cristal' 'es' 'liquid-glass' 'pestañas:6' -pasos $bateria

# ---------- los mismos casos que verificar_demo.sh, en su orden ----------
$muestra = { param($base) Comprobar-Muestra $base }
Caso 'cristal-portada' 'es' 'liquid-glass' '' -esperar 'Portada_Destino'
Caso 'cristal-claro-portada' 'en' 'liquid-glass-claro' '' -esperar 'Portada_Destino'
Caso 'cristal-terminal' 'es' 'liquid-glass' 'terminal' -pasos $muestra
Caso 'cristal-claro-terminal' 'es' 'liquid-glass-claro' 'terminal' -pasos $muestra
Caso 'cristal-pestanas' 'es' 'liquid-glass' 'pestañas:12' -esperar 'CerrarPestana'
$menuNuevo = { Pulsar 'Nuevo'; Comprobar ((Contar '*SFTP*') -ge 1) "$($script:caso): el menu «+» se abre" }
Caso 'cristal-nuevo' 'es' 'liquid-glass' 'nuevo' -pasos $menuNuevo
Caso 'cristal-claro-nuevo' 'en' 'liquid-glass-claro' 'nuevo' -pasos $menuNuevo
Caso 'portada' 'es' 'neo-tokyo' '' -esperar 'Portada_Destino', 'Portada_Conectar' -pasos {
    Guardar-Paso "$($script:caso)-inicio"
    (Buscar 'Portada_Destino').GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('core-01')
    Start-Sleep -Milliseconds 800
    Guardar-Paso "$($script:caso)-coinciden"
    Pulsar 'Portada_Conectar'
    [void]@(Esperar 'CerrarPestana')
    Comprobar ([bool](Buscar 'CerrarPestana' 3)) "$($script:caso): la conexion rapida abre la pestana"
    Comprobar (-not (Buscar 'Portada_Destino' 1)) "$($script:caso): con pestanas no hay portada"
}
Caso 'portada-en' 'en' 'neo-tokyo' '' -esperar 'Portada_Destino'
Caso 'terminal-mobaxterm' 'es' 'mobaxterm-net' 'terminal' -pasos $muestra
Caso 'terminal-neo-tokyo' 'es' 'neo-tokyo' 'terminal' -pasos { param($base) Comprobar-Muestra $base; Comprobar-Palabra $base }
Caso 'terminal-papel' 'es' 'papel' 'terminal' -pasos { param($base) Comprobar-Muestra $base; Comprobar-Parpadeo $base }
Caso 'terminal-bloque' 'es' 'neo-tokyo' 'terminal' -pasos {
    param($base)
    $pantalla = Buscar 'PantallaTerminal'
    $celda = (Get-Content "$base.celda.txt" -Raw).Trim().Split(' ') | ForEach-Object { [double]::Parse($_, [Globalization.CultureInfo]::InvariantCulture) }
    $r = $pantalla.Current.BoundingRectangle
    # (de la fila 1, columna 23, a la fila 4, columna 35: la columna de las IP, como BLOQUE=1,23,4,35 en el Mac)
    Set-Clipboard ' '
    Arrastrar ($r.X + 23.2 * $celda[0]) ($r.Y + 1.5 * $celda[1]) ($r.X + 35.6 * $celda[0]) ($r.Y + 4.5 * $celda[1]) -ConAlt
    $copiado = @((Get-Clipboard -Raw) -split "`r?`n" | ForEach-Object { $_.TrimEnd() } | Where-Object { $_ }) -join '|'
    Comprobar ($copiado -eq 'IP-Address|192.0.2.11|198.51.100.1|203.0.113.5') "$($script:caso): Alt + arrastrar copia la columna de las IP («$copiado»)"
}
Caso 'filtro-lcd' 'es' 'neo-tokyo' 'terminal' -filtro 'lcd' -pasos $muestra
Caso 'filtro-crt' 'es' 'neo-tokyo' 'terminal' -filtro 'crt' -pasos $muestra
Caso 'pestanas' 'es' 'neo-tokyo' 'pestañas:12' -esperar 'CerrarPestana'
$filas = 'SFTP_Fila_sw-acceso-01.cfg'
# (como el Mac: cada SFTP en su pestana, dentro de la ventana; «Vista grafica / Consola» en la barra del explorador)
Caso 'explorador' 'es' 'mobaxterm-net' 'explorador' -esperar $filas -pasos {
    Comprobar ([bool](Buscar 'SFTP_Modo_Grafica' 3)) "$($script:caso): «Vista grafica / Consola» en la barra del explorador"
}
# (en media ventana cada panel lleva la barra corta, sin el filtro y con «mas» al final: nada se sale por la derecha)
Caso 'explorador-vista' 'es' 'neo-tokyo' 'explorador:vista' -esperar $filas -pasos {
    Comprobar ((Contar 'SFTP_Mas') -eq 2) "$($script:caso): la barra corta en los dos paneles ($(Contar 'SFTP_Mas') con «mas»)"
    Comprobar ((Contar 'SFTP_Filtro') -eq 0) "$($script:caso): sin medio filtro cortado"
}
Caso 'explorador-ventana' 'es' 'neo-tokyo' 'explorador' -esperar $filas -pasos {
    $boton = { param($n) Todos (New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty, $n)) | Where-Object { $_.Current.BoundingRectangle.Y -lt 70 } | Select-Object -First 1 }
    # (lo que hay en la ventana aparte, y no en la principal)
    $enSuelta = { param($id)
        $limite = (Get-Date).AddSeconds(8)
        do {
            $v = Ventanas-App | Where-Object { $_.Current.Name -like '*copias-02' } | Select-Object -First 1
            $e = if ($v) { $v.FindFirst($Todo, (New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty, $id))) }
            if ($e -and -not $e.Current.IsOffscreen) { return $e }
            Start-Sleep -Milliseconds 400
        } while ((Get-Date) -lt $limite)
    }
    # (con el panel local a la vista «Enviar a» esta en el menu de la fila: se abre antes y despues de moverla. Cuatro veces:
    #  al pasar de un menu a otro, el globo de ayuda de la pestana salia encima del suyo mas de la mitad de ellas)
    foreach ($i in 1..4) {
        if ($i -gt 1) { Tecla 0x1B }
        Probar-Menu (Buscar $filas) 'ficheros-01 *'
        Tecla 0x1B
        Probar-Menu (& $boton 'copias-02') 'Mover a una ventana nueva'
    }
    $mover = Elementos-Menu | Where-Object { $_.Current.Name -eq 'Mover a una ventana nueva' } | Select-Object -First 1
    if ($mover) { $mover.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
    $fila = & $enSuelta $filas
    Comprobar ([bool]$fila) "$($script:caso): la ventana nueva lleva el explorador conectado"
    Comprobar (-not (& $boton 'copias-02')) "$($script:caso): la pestana ya no esta en la principal"
    Guardar-Paso "$($script:caso)-suelta"
    if ($fila) { Probar-Menu $fila 'ficheros-01 *' }
    [NetDeck.Raton]::keybd_event(0x1B, 0, 0, [UIntPtr]::Zero); [NetDeck.Raton]::keybd_event(0x1B, 0, 2, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 500
    Pulsar 'DevolverPestana'
    Comprobar ([bool](& $boton 'copias-02')) "$($script:caso): «Devolver pestana» la trae a la principal"
    Comprobar (!@(Esperar $filas).Count) "$($script:caso): el explorador vuelve con ella"
    Comprobar (-not (Ventanas-App | Where-Object { $_.Current.Name -like '*copias-02' })) "$($script:caso): y la ventana aparte se cierra sin preguntar"
}
Caso 'explorador-md5' 'es' 'neo-tokyo' 'explorador' -esperar $filas -pasos {
    Probar-Menu (Buscar $filas) '*MD5*'
    $md5 = Elementos-Menu | Where-Object { $_.Current.Name -like '*MD5*' } | Select-Object -First 1
    if ($md5) { $md5.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
    Comprobar (!@(Esperar '*MD5*sw-acceso-01.cfg*').Count) "$($script:caso): sale el MD5 del archivo"
    Comprobar (!@(Esperar 'SFTP_MD5_Hash', 'SFTP_MD5_Conocido').Count) "$($script:caso): la tarjeta del MD5 con «Comparar»"
    $casa = Split-Path $args[0]
    $esperado = (Get-FileHash -Algorithm MD5 (Join-Path $casa 'ficheros\sw-acceso-01.cfg')).Hash.ToLower()
    $hash = Buscar 'SFTP_MD5_Hash' 3
    Comprobar ($hash -and $hash.Current.Name -eq $esperado) "$($script:caso): el MD5 es el del archivo ($esperado)"
    $caja = Buscar 'SFTP_MD5_Conocido' 3
    if ($caja) {
        $valor = $caja.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
        $valor.SetValue('0' * 32)
        Comprobar (!@(Esperar '*No coincide*' 5).Count) "$($script:caso): con otro MD5 dice que no coincide"
        $valor.SetValue("$esperado  sw-acceso-01.cfg")
        Comprobar (!@(Esperar '*Coincide: el archivo es*' 5).Count) "$($script:caso): con el suyo dice que coincide"
    }
}
# (arrastrar una fila sobre una carpeta: se mueve en el servidor)
Caso 'explorador-mover' 'es' 'neo-tokyo' 'explorador' -esperar $filas, 'SFTP_Fila_backups' -pasos {
    $casa = Split-Path $args[0]
    Arrastrar-Fila (Buscar $filas) (Buscar 'SFTP_Fila_backups')
    Comprobar (Esperar-Archivo (Join-Path $casa 'ficheros\backups\sw-acceso-01.cfg')) "$($script:caso): arrastrar a «backups» lo mueve alli"
    Comprobar (!(Test-Path (Join-Path $casa 'ficheros\sw-acceso-01.cfg'))) "$($script:caso): ya no esta donde estaba"
}
# (la flecha ← baja al panel local, que en la demo es Descargas; la segunda vez pregunta)
Caso 'explorador-copiar' 'es' 'mobaxterm-net' 'explorador' -esperar 'SFTP_Fila_sw-acceso-02.cfg' -pasos {
    $bajado = Join-Path $env:USERPROFILE 'Downloads\sw-acceso-02.cfg'
    Remove-Item -Force $bajado -ErrorAction SilentlyContinue
    $c = Centro (Buscar 'SFTP_Fila_sw-acceso-02.cfg'); Clic $c[0] $c[1]
    Pulsar 'Doble_Bajar'
    Comprobar (Esperar-Archivo $bajado) "$($script:caso): la flecha baja el archivo"
    # (al acabar, el panel local lo ensena: hay dos filas con ese nombre y la del servidor es la de la derecha)
    Start-Sleep -Seconds 2
    Pulsar 'Doble_Bajar'
    Comprobar (!@(Esperar 'SFTP_Pregunta_Enviar', 'Saltar' 8).Count) "$($script:caso): si ya esta, pregunta que hacer"
    Guardar-Paso "$($script:caso)-pregunta"
    # («Saltar» y «Mantener los dos» comparten id: se elige por su nombre)
    $saltar = Todo-Visible | Where-Object { $_.Current.AutomationId -eq 'SFTP_Pregunta_Extra' -and $_.Current.Name -eq 'Saltar' } | Select-Object -First 1
    if ($saltar) { $saltar.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
    Remove-Item -Force $bajado -ErrorAction SilentlyContinue
}
# (sin el panel local: «Enviar a…» a la otra pestana SFTP, todas las columnas y «Descargar…», que pregunta la carpeta;
# Esc cierra el menu y, con el explorador en su pestana, ya no se lleva la tarjeta por delante)
Caso 'explorador-completo' 'es' 'neo-tokyo' 'explorador' -esperar 'SFTP_Fila_sw-acceso-03.cfg' -pasos {
    Pulsar 'SFTP_PanelLocal'
    Comprobar (!@(Esperar 'SFTP_EnviarA' 5).Count) "$($script:caso): sin el panel local sale «Enviar a»"
    $c = Centro (Buscar 'SFTP_Fila_sw-acceso-03.cfg'); Clic $c[0] $c[1]
    Guardar-Paso "$($script:caso)-columnas"
    # (la otra pestana SFTP, abierta a la vez y por detras: debe estar ya conectada al verla)
    $boton = { param($n) Todos (New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty, $n)) | Where-Object { $_.Current.BoundingRectangle.Y -lt 70 } | Select-Object -First 1 }
    $otra = & $boton 'ficheros-01'
    if ($otra) {
        $c = Centro $otra; Clic $c[0] $c[1]
        Comprobar (!@(Esperar 'SFTP_Fila_sw-acceso-03.cfg' 2).Count) "$($script:caso): la otra pestana SFTP ya esta conectada al verla"
        [void](Esperar 'SFTP_Fila_sw-acceso-03.cfg' 10)
        Guardar-Paso "$($script:caso)-otra"
        $c = Centro (& $boton 'copias-02'); Clic $c[0] $c[1]
        [void](Esperar 'SFTP_Fila_sw-acceso-03.cfg' 5)
    }
    $enviar = Buscar 'SFTP_EnviarA' 3
    if ($enviar) {
        $p = Centro $enviar; Clic $p[0] $p[1]
        Start-Sleep -Milliseconds 400
        $items = Elementos-Menu
        $nombres = @($items | ForEach-Object { $_.Current.Name }) -join ' | '
        Guardar-Paso "$($script:caso)-enviar"
        Comprobar ([bool]($items | Where-Object { $_.Current.Name -like 'ficheros-01 *' })) "$($script:caso): «Enviar a» ofrece la otra pestana SFTP ($nombres)"
        [NetDeck.Raton]::keybd_event(0x1B, 0, 0, [UIntPtr]::Zero); [NetDeck.Raton]::keybd_event(0x1B, 0, 2, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 500
        Comprobar (!(Elementos-Menu).Count) "$($script:caso): Esc cierra el menu «Enviar a»"
    }
    $bajar = Buscar 'SFTP_Descargar' 8
    Comprobar ([bool]$bajar) "$($script:caso): esta el boton «Descargar»"
    if ($bajar) {
        $p = Centro $bajar; Clic $p[0] $p[1]
        Comprobar (!@(Esperar '*nde guardo*' 8).Count) "$($script:caso): «Descargar» pregunta la carpeta"
        Guardar-Paso "$($script:caso)-carpeta"
        [NetDeck.Raton]::keybd_event(0x1B, 0, 0, [UIntPtr]::Zero); [NetDeck.Raton]::keybd_event(0x1B, 0, 2, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 700
    }
}
# (dos servidores: el lateral de una pestana ssh, que luego se oculta, y una pestana SFTP; se envia de uno a otro)
Caso 'explorador-enviar' 'es' 'neo-tokyo' 'explorador-enviar' -esperar 'SFTP_ConectarYa' -pasos {
    $casa = Split-Path $args[0]
    Pulsar 'SFTP_ConectarYa'
    Comprobar (!@(Esperar 'Doble_Bajar', 'SFTP_Fila_backups' 25).Count) "$($script:caso): se abre el segundo servidor"
    Doble-Clic (Buscar 'SFTP_Fila_backups')
    $archivo = 'SFTP_Fila_core-01-2026-10-14.cfg'
    Comprobar (!@(Esperar $archivo 8).Count) "$($script:caso): doble clic entra en la carpeta"
    $fila = Buscar $archivo 3
    if ($fila) {
        Probar-Menu $fila 'core-01 *'
        Guardar-Paso "$($script:caso)-menu"
        $destino = Elementos-Menu | Where-Object { $_.Current.Name -like 'core-01 *' } | Select-Object -First 1
        if ($destino) { $destino.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
        Comprobar (Esperar-Archivo (Join-Path $casa 'ficheros\core-01-2026-10-14.cfg')) "$($script:caso): llega a la carpeta del otro servidor"
    }
}
Caso 'explorador-local' 'es' 'neo-tokyo' 'explorador' -esperar $filas
# (como en el Mac, los dos paneles en media ventana: a 1300 de ancho cada uno baja de 260 y se va la columna Tamaño. La ✕ de una
#  copia en marcha sigue dentro del panel; el archivo crece a 4 GB para que dé tiempo a verla)
Caso 'explorador-local-vista' 'es' 'neo-tokyo' 'explorador:vista' -esperar $filas -pasos {
    $grande = [IO.File]::OpenWrite((Join-Path (Split-Path $args[0]) 'ficheros\firmware\ios-xe-17.12.bin'))
    try { $grande.SetLength(4GB) } finally { $grande.Close() }
    Comprobar ((Contar 'Tamaño') -ge 2) "$($script:caso): con sitio, los dos paneles llevan la columna Tamaño"
    Encoger 1300
    Comprobar ((Contar 'Nombre') -ge 2 -and (Contar 'Tamaño') -eq 0) "$($script:caso): en media ventana, sólo el nombre"
    $c = Centro (Buscar 'SFTP_Fila_firmware'); Clic $c[0] $c[1]
    Pulsar 'Doble_Bajar'
    $x = Buscar 'SFTP_CancelarCopia' 8
    $panel = (Buscar $filas).Current.BoundingRectangle
    $sitio = if ($x) { $x.Current.BoundingRectangle }
    # (mide 30: si el panel la corta, Windows da sólo el trozo que se ve)
    Comprobar ($x -and -not $x.Current.IsOffscreen -and $sitio.Width -ge 29 -and $sitio.Right -le $panel.Right) "$($script:caso): la ✕ de la copia, entera y dentro del panel ($sitio en $panel)"
    # (los textos del pie y de la cola ceden a partes iguales, a unos 40 y 60 px: en la 1.2.6, de «Quitar las acabadas» se veían 12)
    $textos = 'SFTP_Elegidos', 'SFTP_EtiquetaTransferencias', 'SFTP_Conexion', 'SFTP_ComprobarMD5', 'SFTP_QuitarAcabadas'
    # (los del panel del servidor: el de este equipo lleva los suyos a la izquierda)
    $vistos = @(Todo-Visible | Where-Object { $textos -contains $_.Current.AutomationId -and $_.Current.BoundingRectangle.X -ge $panel.X })
    foreach ($id in $textos) {
        $r = $vistos | Where-Object { $_.Current.AutomationId -eq $id } | Select-Object -First 1 | ForEach-Object { $_.Current.BoundingRectangle }
        Comprobar ($r -and $r.Width -ge 25 -and $r.Right -le $panel.Right) "$($script:caso): $id cede sin salirse ($r)"
    }
    Guardar-Paso "$($script:caso)-copia"
    if ($x) { $c = Centro $x; Clic $c[0] $c[1] }
    Comprobar (!@(Esperar 'cancelada' 8).Count) "$($script:caso): un clic en ella cancela la copia"
    Remove-Item -Recurse -Force (Join-Path $env:USERPROFILE 'Downloads\firmware') -ErrorAction SilentlyContinue
}
# (se cae el servidor en ese panel estrecho: los dos botones ceden, con su relleno a la vista; antes se salían por los lados)
Caso 'explorador-caido' 'es' 'neo-tokyo' 'explorador:vista' -esperar $filas -pasos {
    Encoger 1300
    $panel = (Buscar $filas).Current.BoundingRectangle
    $carpeta = Buscar 'SFTP_Fila_backups'
    Get-Process sftp-server -ErrorAction SilentlyContinue | Stop-Process -Force
    Doble-Clic $carpeta
    Comprobar (!@(Esperar 'SFTP_Reintentar', 'SFTP_AbrirConsola').Count) "$($script:caso): sin conexion, «Reintentar» y «Abrir la consola»"
    $boton = (Buscar 'SFTP_AbrirConsola' 1).Current.BoundingRectangle
    $letra = Todo-Visible | Where-Object { $_.Current.Name -eq 'Abrir la consola' -and $_.Current.ControlType -eq [System.Windows.Automation.ControlType]::Text } | Select-Object -First 1
    $texto = if ($letra) { $letra.Current.BoundingRectangle }
    Comprobar ($letra -and $texto.Width -ge 25 -and $boton.Right - $texto.Right -ge 8 -and $boton.Right -le $panel.Right + 1) "$($script:caso): «Abrir la consola» cede sin salirse ($texto en $boton)"
}
# (la barra de encima de la consola sftp: su ayuda, en una línea si cabe y en dos en un panel estrecho, como en el Mac; antes se cortaba)
Caso 'explorador-consola' 'es' 'neo-tokyo' 'explorador:vista' -esperar $filas -pasos {
    Pulsar 'SFTP_Modo_Consola'
    foreach ($medida in @(1300, 1), @(1000, 2)) {
        Encoger $medida[0]
        $ayuda = Todo-Visible | Where-Object { $_.Current.Name -like 'sftp> put*' } | Select-Object -First 1
        $r = if ($ayuda) { $ayuda.Current.BoundingRectangle }
        Comprobar ($ayuda -and [Math]::Round($r.Height / 14) -eq $medida[1]) "$($script:caso): a $($medida[0]) de ancho, la ayuda de la consola en $($medida[1]) linea(s) ($r)"
    }
}
# (en Windows el panel de al lado espera a que entre la conexion: «Conectar ya» lo abre sin esperar)
Caso 'panel-sftp' 'es' 'neo-tokyo' 'panel-sftp' -esperar 'SFTP_ConectarYa' -pasos {
    Pulsar 'SFTP_ConectarYa'
    Comprobar (!@(Esperar $filas).Count) "$($script:caso): salen los archivos"
}
Caso 'macros' 'es' 'neo-tokyo' 'macros' -esperar 'Macros_Guardar', 'Macros_Reproducir' -pasos {
    # la capa del panel tapa la barra de arriba: un clic de ratón (Invoke la atravesaría) no cambia de panel
    $c = Centro (Buscar 'Ajustes')
    Clic $c[0] $c[1]
    Start-Sleep -Seconds 1
    Comprobar ((Buscar 'Macros_Guardar' 2) -and -not (Buscar 'Ajustes_Seccion_contrasenas' 1)) "$($script:caso): un clic en Ajustes no cambia de panel"
}
Caso 'macros-en' 'en' 'neo-tokyo' 'macros' -esperar 'Macros_Guardar', 'Macros_Reproducir'
Caso 'tuneles' 'es' 'neo-tokyo' 'tuneles' -esperar 'Tuneles_Nuevo'
Caso 'tuneles-fallo' 'es' 'neo-tokyo' 'tuneles' -esperar 'Tuneles_Nuevo' -errorEsperado '✗ Túnel «túnel»: no responde*' -pasos {
    Pulsar 'Tuneles_Guardar'; Pulsar 'Tuneles_Duplicar'; Pulsar 'Tuneles_Guardar'; Pulsar 'Tunel_Iniciar_túnel'
    Comprobar ((Buscar 'Tunel_Iniciar_túnel').Current.Name -eq 'Parar') "$($script:caso): al iniciarlo, su boton pasa a «Parar»"
    # (sin nadie al otro lado, ssh se rinde a los 20 s)
    Clic-Mientras (Buscar 'Tunel_túnel') { (Buscar 'Tunel_Iniciar_túnel').Current.Name -eq 'Iniciar' } 'el tunel falla' 30
    $nombre = (Buscar 'Tuneles_Nombre').GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value
    Comprobar ($nombre -eq 'túnel') "$($script:caso): y el clic lo elige («$nombre»)"
    Comprobar-Elegida 'Tunel_túnel'
}
$espacios = {
    $caja = Buscar 'Espacios_Nombre'
    $caja.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue('demo')
    Pulsar 'Espacios_Guardar'
    # (como el Mac, el mensaje «guardado» no se ve: sólo lo importante sale como aviso. Cada fila de la lista es «Espacio_<nombre>»)
    Comprobar (!@(Esperar 'Espacio_demo' 5).Count -and (Contar 'Espacio_demo') -eq 1) "$($script:caso): el espacio queda guardado en la lista"
}
Caso 'espacios' 'es' 'neo-tokyo' 'espacios' -esperar 'Espacios_Nombre' -pasos $espacios
Caso 'espacios-en' 'en' 'neo-tokyo' 'espacios' -esperar 'Espacios_Nombre' -pasos $espacios
Caso 'espacios-abrir' 'es' 'neo-tokyo' 'espacios' -esperar 'Espacios_Nombre' -pasos {
    & $espacios
    $cuantas = (Pestanas).Count
    Pulsar 'Espacios_Abrir'
    Start-Sleep -Seconds 1
    Comprobar ((Pestanas).Count -eq $cuantas + 2) "$($script:caso): al abrirlo vuelven sus dos pestañas"
}
# («Mas opciones» va al final del formulario: basta con que este, aunque haya que desplazarse)
Caso 'sesion-nueva' 'es' 'neo-tokyo' 'sesion-nueva' -esperar 'Editor_Guardar' -pasos {
    Comprobar ([bool](Buscar 'Editor_MasOpciones' 5)) "$($script:caso): el formulario tiene «Mas opciones»"
    Pulsar 'Logo_router'
    Start-Sleep -Milliseconds 500
    $marca = (Buscar 'Logo_router').Current.ItemStatus
    Comprobar ($marca -eq 'elegido') "$($script:caso): el logo pulsado queda elegido («$marca»)"
}
# (con el primer logo y los ultimos de su fila y de la rejilla: en Ajustes hay menos ancho y se cortaban)
Caso 'ajustes-sesiones' 'es' 'neo-tokyo' 'settings:sesiones' -esperar 'Logo_auto', 'Logo_cortafuegos', 'Logo_sede'
Caso 'ajustes-general' 'en' 'neo-tokyo' 'settings:general' -esperar 'Barra_NuevaLocal'
Caso 'barra-reducida' 'es' 'neo-tokyo' 'pestañas:12' -ocultos 'Macros,Tuneles,DividirTerminal,Llavero,MultiExec,Espacios' -pasos {
    Comprobar ((Contar 'Macros') -eq 0 -and (Contar 'Llavero') -eq 0) "$($script:caso): los iconos ocultos no salen"
}
Caso 'barra-minima-en' 'en' 'neo-tokyo' 'nuevo' -ocultos 'NuevaLocal,PegarSeguro,Macros,Tuneles,DividirTerminal,Llavero,MultiExec,BuscarTerminal,Espacios,ExploradorSFTP,MostrarSesiones' -esperar 'Nuevo', 'Ajustes' -pasos {
    Comprobar ((Contar 'PegarSeguro') -eq 0 -and (Contar 'NuevaLocal') -eq 0) "$($script:caso): solo quedan «+» y Ajustes"
}
Caso 'ajustes-contrasenas' 'es' 'neo-tokyo' 'settings:contraseñas' -esperar 'Contrasenas_Nueva'
Caso 'ajustes-credencial' 'es' 'neo-tokyo' 'settings:credencial' -esperar 'Llavero_Nombre', 'Llavero_Guardar'
Caso 'password-selector' 'es' 'neo-tokyo' 'password-selector' -esperar 'AvisoClave_Escribir'
Caso 'password-selector-en' 'en' 'papel' 'password-selector' -esperar 'AvisoClave_Escribir'
Caso 'credencial-bloqueada' 'es' 'neo-tokyo' 'credencial-bloqueada' -esperar 'Llavero_Desbloquear'
Caso 'credencial-bloqueada-en' 'en' 'papel' 'credencial-bloqueada' -esperar 'Llavero_Desbloquear'
Caso 'ajustes-terminal' 'es' 'neo-tokyo' 'settings:terminal' -esperar 'Ajustes_Historial'
Caso 'ajustes-pegar' 'en' 'papel' 'settings:terminal:pegar' -esperar 'Ajustes_Historial'
$pegado = {
    $caja = Buscar 'PegarSeguro_Texto'
    $valor = if ($caja) { $caja.Current.Name } else { '' }          # (un texto, no una caja)
    Comprobar ($valor.Contains('interface GigabitEthernet0/0/1') -and $valor.Contains('reload')) "$($script:caso): se ven las cinco lineas, con «reload»"
}
Caso 'pegar-revision' 'es' 'neo-tokyo' 'pegar' -esperar 'PegarSeguro_Texto' -pasos $pegado
Caso 'pegar-revision-en' 'en' 'papel' 'pegar' -esperar 'PegarSeguro_Texto' -pasos $pegado
Caso 'ajustes-temas' 'es' 'neo-tokyo' 'settings:temas' -esperar 'Tema_neo-tokyo'
Caso 'ajustes-resaltado' 'es' 'neo-tokyo' 'settings:resaltado' -esperar 'Ajustes_Resaltado'
Caso 'ajustes-botones' 'es' 'neo-tokyo' 'settings:botones' -esperar 'Botones_Nuevo' -pasos {
    Comprobar-Elegida 'Ajustes_Seccion_botones'
    Pulsar 'Ajustes_PosicionBotones_abajo'
    $marcadas = @('arriba', 'abajo', 'oculta' | Where-Object { (Buscar "Ajustes_PosicionBotones_$_").Current.ItemStatus }) -join ' '
    Comprobar ($marcadas -eq 'abajo') "$($script:caso): la opción pulsada queda marcada («$marcadas»)"
    Guardar-Paso "$($script:caso)-panel"
    # con Ajustes abierto, el clic sobre su icono cae en la capa y los cierra, como cualquier clic fuera
    $c = Centro (Buscar 'Ajustes')
    Clic $c[0] $c[1]
    Start-Sleep -Seconds 1
    Comprobar (-not (Buscar 'Ajustes_Seccion_botones' 1)) "$($script:caso): un clic fuera cierra Ajustes"
}
Caso 'asistente' 'es' 'neo-tokyo' 'setup:0' -esperar 'Asistente_Paso', 'Asistente_OmitirTodo'
Caso 'buscar-registros' 'es' 'neo-tokyo' 'buscar-registros' -esperar 'BuscarRegistros_Consulta', '*core-01*' -pasos {
    Set-Clipboard ' '
    Pulsar 'BuscarRegistros_CopiarRuta'
    $ruta = "$(Get-Clipboard -Raw)".Trim()
    Comprobar ($ruta -like '?:\*.log' -and (Test-Path -LiteralPath $ruta)) "$($script:caso): «Copiar ruta» copia la del registro («$ruta»)"
    Pulsar 'BuscarRegistros_CopiarLinea'
    $linea = "$(Get-Clipboard -Raw)".Trim()
    Comprobar ($linea -like '*192.0.2.1*' -and (Get-Content -LiteralPath $ruta -Raw -Encoding UTF8).Contains($linea)) "$($script:caso): «Copiar línea» copia la elegida («$linea»)"
}
Caso 'buscar-registros-en' 'en' 'papel' 'buscar-registros:aa:bb:cc:dd:ee:ff' -esperar 'BuscarRegistros_Consulta'
# (la barra de menus del Mac, dentro de la ventana: con un menu abierto, la flecha derecha pasa al siguiente)
Caso 'menu-barra' 'es' 'neo-tokyo' 'pestañas:3' -esperar 'Menu_Archivo' -pasos {
    Pulsar 'Menu_Archivo'
    $nombres = @(Elementos-Menu | ForEach-Object { $_.Current.Name }) -join '|'
    Comprobar ($nombres -like '*Nueva terminal local*Cerrar pestaña*') "$($script:caso): «Archivo» tiene sus ordenes («$nombres»)"
    Guardar-Paso "$($script:caso)-archivo"
    Tecla 0x27                                                      # (flecha derecha)
    $nombres = @(Elementos-Menu | ForEach-Object { $_.Current.Name }) -join '|'
    Comprobar ($nombres -like '*Copiar*Pegar*Seleccionar todo*') "$($script:caso): la flecha pasa a «Edicion» («$nombres»)"
    Guardar-Paso "$($script:caso)-edicion"
    Tecla 0x1B
    Comprobar (!(Elementos-Menu).Count) "$($script:caso): Esc lo cierra"
}
Caso 'menu-archivo' 'es' 'neo-tokyo' 'explorador' -esperar $filas -pasos { Probar-Menu (Buscar $filas) '*MD5*' }
Caso 'menu-fila-cortada' 'es' 'neo-tokyo' 'explorador' -esperar $filas -pasos {
    $ultima = Todo-Visible | Where-Object { $_.Current.AutomationId -like 'SFTP_Fila_sw-*' } |
        Sort-Object { $_.Current.BoundingRectangle.Y } | Select-Object -Last 1
    Probar-Menu $ultima
}
Caso 'menu-fondo-lista' 'es' 'neo-tokyo' 'explorador' -sub 'firmware' -esperar 'SFTP_Fila_ios-xe-17.12.bin' -pasos {
    $r = (Buscar 'SFTP_Fila_ios-xe-17.12.bin').Current.BoundingRectangle
    Clic ($r.X + 60) ($r.Y + $r.Height + 120) -Derecho
    $items = Elementos-Menu
    Comprobar ($items.Count -ge 1 -and -not ($items | Where-Object { $_.Current.Name -like '*MD5*' })) "$($script:caso): sale el menu del fondo ($($items.Count) opciones)"
}
Caso 'menu-pestana' 'es' 'neo-tokyo' 'pestañas:3' -pasos { Probar-Menu (Pestanas | Select-Object -Index 1) }
Caso 'menu-sesion' 'es' 'neo-tokyo' 'nuevo' -esperar 'Sesion_bastion' -pasos { Probar-Menu (Buscar 'Sesion_bastion') }
Caso 'menu-grupo' 'es' 'neo-tokyo' 'nuevo' -esperar 'Grupo_Core' -pasos {
    Probar-Menu (Buscar 'Grupo_Core')
    $nombres = @(Elementos-Menu | ForEach-Object { $_.Current.Name }) -join '|'
    Comprobar ($nombres -ceq 'Abrir las 3|Abrir las 3 en vista dividida|Nueva sesión en «Core»|Gestionar el grupo…') "$($script:caso): el menú del grupo («$nombres»)"
}
Caso 'menu-terminal' 'es' 'neo-tokyo' 'terminal' -pasos {
    $c = Centro (Buscar 'PantallaTerminal')
    # (con «Pegar con clic derecho», que viene puesto, el menú sale con Ctrl, como en el Mac)
    [NetDeck.Raton]::keybd_event(0x11, 0, 0, [UIntPtr]::Zero)
    Clic $c[0] $c[1] -Derecho
    [NetDeck.Raton]::keybd_event(0x11, 0, 2, [UIntPtr]::Zero)
    $nombres = @(Elementos-Menu | ForEach-Object { $_.Current.Name }) -join '|'
    Comprobar ($nombres -like 'Copiar*Pegar*Seleccionar todo*Buscar en la salida*') "$($script:caso): el menú del terminal («$nombres»)"
    Set-Clipboard ' '
    # (no «$todo»: PowerShell no distingue mayusculas y taparia el $Todo con el que busca «Buscar»)
    $opcion = Elementos-Menu | Where-Object { $_.Current.AutomationId -eq 'Terminal_SeleccionarTodo' } | Select-Object -First 1
    if ($opcion) { $opcion.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() }
    Start-Sleep -Seconds 1
    Comprobar ((Get-Clipboard -Raw) -match 'GigabitEthernet0/0/0') "$($script:caso): «Seleccionar todo» coge la salida"
    # y el teclado vuelve al terminal: lo que se teclea sale en él, no se lo queda el menú
    foreach ($t in 0x51, 0x5A, 0x51) { Tecla $t }          # «qzq»
    Comprobar ((Buscar 'PantallaTerminal').Current.Name -match 'qzq') "$($script:caso): tras «Seleccionar todo», el foco vuelve al terminal"
}

# (el botón de cerrar de Windows: con pestañas en marcha pregunta, y «Cancelar» las deja como estaban)
Caso 'cerrar-con-conexiones' 'es' 'neo-tokyo' 'pestañas:3' -seCierra -pasos {
    $cuantas = (Pestanas).Count
    $ventana = Ventanas-App | Where-Object { $_.Current.Name -eq 'Terminal NetDeck' } | Select-Object -First 1
    $ventana.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    Comprobar (!@(Esperar 'CerrarVentana_Cancelar').Count) "$($script:caso): pregunta antes de cerrar"
    Guardar-Paso "$($script:caso)-pregunta"
    Pulsar 'CerrarVentana_Cancelar'
    $script:app.Refresh()
    Comprobar (-not $script:app.HasExited -and (Pestanas).Count -eq $cuantas) "$($script:caso): «Cancelar» deja las $cuantas pestañas"
    $ventana.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    [void]@(Esperar 'CerrarVentana_Enviar')
    Pulsar 'CerrarVentana_Enviar'
    Comprobar ($script:app.WaitForExit(15000)) "$($script:caso): al confirmar se cierra la app"
}

# (cerrar y volver a abrir: la ventana sale donde estaba y la portada reabre las pestañas)
Caso 'reabrir' 'es' 'neo-tokyo' 'pestañas:3' -seCierra -pasos {
    $deLaApp = { Ventanas-App | Where-Object { $_.Current.Name -eq 'Terminal NetDeck' } | Select-Object -First 1 }
    $cuantas = (Pestanas).Count
    $ventana = & $deLaApp
    $ventana.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Normal)
    Start-Sleep -Seconds 1
    $mover = $ventana.GetCurrentPattern([System.Windows.Automation.TransformPattern]::Pattern)
    $mover.Resize(900, 620)
    $mover.Move(60, 40)
    Start-Sleep -Seconds 1
    $antes = $ventana.Current.BoundingRectangle
    $ventana.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    [void]@(Esperar 'CerrarVentana_Enviar')
    Pulsar 'CerrarVentana_Enviar'
    Comprobar ($script:app.WaitForExit(15000)) "$($script:caso): la app se cierra"
    # (sin accion la demo no abre su terminal: sale la portada, que es donde se ofrece reabrirlas)
    $env:NETDECK_SNAPSHOT_ACTION = ''
    $script:app = Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe) -PassThru -ArgumentList '-idioma', $idioma
    Start-Sleep -Seconds 10
    $ventana = & $deLaApp
    $ahora = $ventana.Current.BoundingRectangle
    Comprobar ([Math]::Abs($ahora.X - $antes.X) -le 16 -and [Math]::Abs($ahora.Y - $antes.Y) -le 16 -and [Math]::Abs($ahora.Width - $antes.Width) -le 16) "$($script:caso): la ventana sale donde estaba ($antes → $ahora)"
    $sin = (Pestanas $ahora.Y).Count
    $entrada = Buscar 'Portada_Reabrir' 8
    Comprobar ([bool]($entrada -and $entrada.Current.Name -like "Reabrir las $cuantas de la última vez*")) "$($script:caso): la portada ofrece reabrirlas"
    Guardar-Paso "$($script:caso)-portada"
    if ($entrada) { Pulsar 'Portada_Reabrir' }
    Start-Sleep -Seconds 3
    # (con la ventana estrecha, la tira esconde las que no caben: se cuentan maximizada)
    $ventana = & $deLaApp
    $ventana.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Maximized)
    Start-Sleep -Seconds 2
    $despues = (Pestanas 0).Count
    Comprobar ($despues -ge $sin + $cuantas) "$($script:caso): vuelven las $cuantas pestañas (había $sin, ahora $despues)"
}

# ---------- resumen ----------
$tabla = @('| Caso | Resultado | Nota |', '|---|---|---|') + @($script:resultados | ForEach-Object { "| $($_.Caso) | $($_.Resultado) | $($_.Nota) |" })
$tabla | Set-Content -Encoding UTF8 (Join-Path $Salida 'resumen.md')
$bien = @($script:resultados | Where-Object Resultado -eq 'BIEN').Count
$mal = @($script:resultados | Where-Object Resultado -eq 'FALLA').Count
$no = @($script:resultados | Where-Object Resultado -eq 'NO EXISTE').Count
Write-Host "Demo Windows: $bien bien, $mal con fallos, $no que no existen en Windows"
if ($env:GITHUB_STEP_SUMMARY) { @("## Demo Windows: $bien bien, $mal con fallos, $no que no existen", '') + $tabla | Add-Content -Encoding UTF8 $env:GITHUB_STEP_SUMMARY }
if ($mal) { Write-Host "Fallos: $($script:fallos -join '; ')"; exit 1 }
exit 0
