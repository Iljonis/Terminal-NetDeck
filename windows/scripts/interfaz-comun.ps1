# Piezas comunes de los bancos de interfaz (probar-interfaz.ps1 y verificar-demo.ps1): abrir la app, encontrar y pulsar
# controles por UI Automation y sacar capturas. Quien lo carga define antes $Exe y $Salida.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
Add-Type -Namespace NetDeck -Name Escritorio -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr ventana);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr ventana, int modo);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[System.Runtime.InteropServices.DllImport("user32.dll", EntryPoint = "SendMessageW")] public static extern System.IntPtr SendMessage(System.IntPtr ventana, uint mensaje, System.IntPtr w, System.IntPtr l);
'@
[void][NetDeck.Escritorio]::SetProcessDPIAware()

$AE = [System.Windows.Automation.AutomationElement]
$Todo = [System.Windows.Automation.TreeScope]::Descendants
$script:app = $null
$script:paso = 0
$script:fallos = @()

function Abrir-App([string]$idioma = 'es') {
    $script:app = Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe) -PassThru -ArgumentList '-idioma', $idioma
    $limite = (Get-Date).AddSeconds(60)
    do {
        Start-Sleep -Milliseconds 500
        $script:app.Refresh()
        if ($script:app.HasExited) { throw "La app se ha cerrado al arrancar (codigo $($script:app.ExitCode))" }
    } while ($script:app.MainWindowHandle -eq [IntPtr]::Zero -and (Get-Date) -lt $limite)
    if ($script:app.MainWindowHandle -eq [IntPtr]::Zero) { throw 'No aparece la ventana principal' }
    [void][NetDeck.Escritorio]::ShowWindow($script:app.MainWindowHandle, 3)       # (maximizada)
    [void][NetDeck.Escritorio]::SetForegroundWindow($script:app.MainWindowHandle)
    Start-Sleep -Seconds 6
}

function Cerrar-App {
    if ($script:app -and -not $script:app.HasExited) { Stop-Process -Id $script:app.Id -Force; [void]$script:app.WaitForExit(15000) }
}

# Todas las ventanas de la app: un globo de ayuda, un menu o un desplegable son ventanas aparte y, a veces, Windows da una
# de ellas como «ventana principal»
function Ventanas-App {
    $suyas = New-Object System.Windows.Automation.PropertyCondition($AE::ProcessIdProperty, $script:app.Id)
    return @($AE::RootElement.FindAll([System.Windows.Automation.TreeScope]::Children, $suyas))
}

# Con un globo de ayuda abierto, WinUI no deja bajar desde la ventana hasta su contenido, pero si subir desde un control:
# ademas de las ventanas, se busca desde los contenedores de lo que hay en varios puntos de la pantalla
function Raices {
    $raices = @(Ventanas-App)
    $zona = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $arbol = [System.Windows.Automation.TreeWalker]::RawViewWalker
    foreach ($f in @(0.5, 0.5), @(0.29, 0.6), @(0.7, 0.3)) {
        try {
            $e = $AE::FromPoint((New-Object System.Windows.Point ($zona.Width * $f[0]), ($zona.Height * $f[1])))
            while ($e -and $e.Current.ProcessId -eq $script:app.Id -and $e.Current.ClassName -ne 'WinUIDesktopWin32WindowClass') {
                $raices += $e
                $e = $arbol.GetParent($e)
            }
        } catch {}
    }
    return $raices
}

function Todos($condicion) {
    $vistos = @{}
    return @(foreach ($r in Raices) {
        foreach ($e in $r.FindAll($Todo, $condicion)) {
            $clave = $e.GetRuntimeId() -join '.'
            if (-not $vistos.ContainsKey($clave)) { $vistos[$clave] = $true; $e }
        }
    })
}

function Buscar([string]$id, [int]$segundos = 10) {
    $condicion = New-Object System.Windows.Automation.PropertyCondition($AE::AutomationIdProperty, $id)
    $limite = (Get-Date).AddSeconds($segundos)
    do {
        foreach ($r in Raices) {
            $e = $r.FindFirst($Todo, $condicion)
            if ($e) { return $e }
        }
        Start-Sleep -Milliseconds 300
    } while ((Get-Date) -lt $limite)
    return $null
}

# Que ve UI Automation en este momento: para entender un «no esta el control»
function Diagnostico([string]$base) {
    $cualquiera = [System.Windows.Automation.Condition]::TrueCondition
    $script:app.Refresh()
    $lineas = @("responde=$($script:app.Responding) principal=$($script:app.MainWindowHandle) titulo=$($script:app.MainWindowTitle)")
    foreach ($v in Ventanas-App) {
        $c = $v.Current
        try { $n = $v.FindAll($Todo, $cualquiera).Count; $h = $v.FindAll([System.Windows.Automation.TreeScope]::Children, $cualquiera).Count; $n = "$n hijos=$h" }
        catch { $n = "error: $($_.Exception.Message)" }
        $lineas += "ventana hwnd=$($c.NativeWindowHandle) clase=$($c.ClassName) nombre=$($c.Name) descendientes=$n"
    }
    foreach ($punto in (New-Object System.Windows.Point 561, 255), (New-Object System.Windows.Point 1060, 700)) {
        try { $c = $AE::FromPoint($punto).Current; $lineas += "en $punto : $($c.ControlType.ProgrammaticName) id=$($c.AutomationId) nombre=$($c.Name) pid=$($c.ProcessId) app=$($script:app.Id)" }
        catch { $lineas += "en $punto : $($_.Exception.Message)" }
    }
    # De «Contrasenas» (en Ajustes) hacia arriba: quien lo contiene y con que identificador
    try {
        $e = $AE::FromPoint((New-Object System.Windows.Point 561, 255))
        $arbol = [System.Windows.Automation.TreeWalker]::RawViewWalker
        for ($i = 0; $e -and $i -lt 12; $i++) {
            $c = $e.Current
            $lineas += "  cadena $i : $($c.ControlType.ProgrammaticName) id=$($c.AutomationId) clase=$($c.ClassName) nombre=$($c.Name) fuera=$($c.IsOffscreen)"
            $e = $arbol.GetParent($e)
        }
    } catch { $lineas += "cadena: $($_.Exception.Message)" }
    $lineas | Set-Content -Encoding UTF8 "$base-diagnostico.txt"
    $lineas | ForEach-Object { Write-Host "DIAG $_" }
}

# Captura de la pantalla y arbol de controles visibles (nunca el contenido de las cajas de contrasena)
function Guardar-Paso([string]$nombre) {
    $script:paso++
    # (la demo nombra las capturas como la del Mac, sin numero delante)
    $base = Join-Path $Salida $(if ($script:sinNumero) { $nombre } else { '{0:00}-{1}' -f $script:paso, $nombre })
    Start-Sleep -Milliseconds 800
    try {
        $zona = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $mapa = New-Object System.Drawing.Bitmap $zona.Width, $zona.Height
        $g = [System.Drawing.Graphics]::FromImage($mapa)
        $g.CopyFromScreen($zona.Location, [System.Drawing.Point]::Empty, $zona.Size)
        $mapa.Save("$base.png", [System.Drawing.Imaging.ImageFormat]::Png)
        $g.Dispose(); $mapa.Dispose()
    } catch { Write-Warning "Sin captura en $nombre : $($_.Exception.Message)" }
    try {
        $lineas = foreach ($e in Todos ([System.Windows.Automation.Condition]::TrueCondition)) {
            $c = $e.Current
            if ($c.IsOffscreen) { continue }
            '{0} id={1} nombre={2} activo={3}' -f ($c.ControlType.ProgrammaticName -replace 'ControlType.', ''), $c.AutomationId, $c.Name, $c.IsEnabled
        }
        $lineas | Set-Content -Encoding UTF8 "$base.txt"
    } catch { Write-Warning "Sin arbol en $nombre : $($_.Exception.Message)" }
    Write-Host "paso $($script:paso): $nombre"
    if ($nombre -like 'no-esta*') { try { Diagnostico $base } catch { Write-Warning "Sin diagnostico: $($_.Exception.Message)" } }
}

function Pulsar([string]$id) {
    $e = Buscar $id
    if (!$e) { Guardar-Paso "no-esta-$id"; throw "No esta el control $id" }
    # (un boton que depende de lo que se acaba de escribir se enciende un instante despues: se espera, como una persona)
    $limite = (Get-Date).AddSeconds(5)
    while (-not $e.Current.IsEnabled -and (Get-Date) -lt $limite) { Start-Sleep -Milliseconds 50 }
    if (-not $e.Current.IsEnabled) { Guardar-Paso "apagado-$id"; throw "El control $id sigue apagado a los 5 s" }
    $patron = $null
    if ($e.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$patron)) { $patron.Invoke() }
    else { $e.SetFocus(); [System.Windows.Forms.SendKeys]::SendWait(' ') }
    Start-Sleep -Seconds 1
}

# Las opciones del menu abierto. (Los titulos de la barra de menus tambien son MenuItem: no cuentan)
function Elementos-Menu {
    $c = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::MenuItem)
    return @(Todos $c | Where-Object { -not $_.Current.IsOffscreen -and $_.Current.AutomationId -notlike 'Menu_*' })
}

function Comprobar([bool]$bien, [string]$que) {
    if ($bien) { Write-Host "BIEN  $que" } else { Write-Host "FALLA $que"; $script:fallos += $que }
}

function Cerrar-Paneles {
    [void][NetDeck.Escritorio]::SetForegroundWindow($script:app.MainWindowHandle)
    [System.Windows.Forms.SendKeys]::SendWait('{ESC}')
    Start-Sleep -Milliseconds 500
    [System.Windows.Forms.SendKeys]::SendWait('{ESC}')
    Start-Sleep -Milliseconds 500
}
