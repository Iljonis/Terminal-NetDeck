# Abre NetDeckWindows.exe con datos de prueba y maneja su interfaz como una persona (UI Automation y teclado): la primera
# vez, Ajustes -> Contrasenas -> Nueva -> rellenar -> Guardar, y comprueba en el Administrador de credenciales que ha quedado.
# Deja capturas y el arbol de controles de cada paso en -Salida. Lo usa windows-release.yml (job «probar-interfaz»); solo
# tiene sentido en un Windows desechable, porque escribe en el Administrador de credenciales del usuario (y lo borra al acabar).
#
# Uso: powershell.exe -NoProfile -ExecutionPolicy Bypass -File windows/scripts/probar-interfaz.ps1 -Exe <NetDeckWindows.exe> -Salida <carpeta>
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string]$Salida
)
$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $Exe)) { throw "No esta $Exe" }
New-Item -ItemType Directory -Force $Salida | Out-Null
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
Add-Type -Namespace NetDeck -Name Escritorio -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr ventana);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool ShowWindow(System.IntPtr ventana, int modo);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
'@
[void][NetDeck.Escritorio]::SetProcessDPIAware()

$env:NETDECK_HOME = Join-Path $env:TEMP ('netdeck-interfaz-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $env:NETDECK_HOME | Out-Null

$AE = [System.Windows.Automation.AutomationElement]
$Todo = [System.Windows.Automation.TreeScope]::Descendants
$script:app = $null
$script:paso = 0
$script:fallos = @()

function Abrir-App {
    $script:app = Start-Process -FilePath $Exe -WorkingDirectory (Split-Path $Exe) -PassThru -ArgumentList '-idioma', 'es'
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
    $base = Join-Path $Salida ('{0:00}-{1}' -f $script:paso, $nombre)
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
    $patron = $null
    if ($e.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$patron)) { $patron.Invoke() }
    else { $e.SetFocus(); [System.Windows.Forms.SendKeys]::SendWait(' ') }
    Start-Sleep -Seconds 1
}

# El engranaje de la barra abre un menu; la primera opcion es «Ajustes…»
function Abrir-Ajustes {
    Pulsar 'Ajustes'
    $boton = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
    $opcion = @(Todos $boton | Where-Object { $_.Current.Name -match '^(Ajustes|Settings)\W$' }) | Select-Object -First 1
    if (!$opcion) { Guardar-Paso 'no-esta-la-opcion-Ajustes'; throw 'El menu del engranaje no tiene Ajustes' }
    $opcion.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Start-Sleep -Seconds 1
}

# Escribe como una persona: foco y teclado (asi salta textChanged / passwordChanged, que es lo que activa «Guardar»)
function Escribir($elemento, [string]$texto) {
    [void][NetDeck.Escritorio]::SetForegroundWindow($script:app.MainWindowHandle)
    $elemento.SetFocus()
    Start-Sleep -Milliseconds 400
    [System.Windows.Forms.SendKeys]::SendWait($texto)
    Start-Sleep -Milliseconds 600
}

# Las dos cajas de contrasena del panel, en el orden en que salen
function Cajas-Clave {
    $condicion = New-Object System.Windows.Automation.PropertyCondition($AE::IsPasswordProperty, $true)
    return @(Todos $condicion | Where-Object { -not $_.Current.IsOffscreen })
}

function Credencial-Guardada([string]$nombre) {
    return [bool](cmdkey.exe /list | Select-String -SimpleMatch "netdeck:$nombre")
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

# Pulsa un control, saca la captura de lo que abre y lo cierra; si no esta, se apunta y se sigue
function Visitar([string]$id, [string]$nombre) {
    try {
        Pulsar $id
        Guardar-Paso "ver-$nombre"
    } catch { Comprobar $false "recorrido: $nombre ($($_.Exception.Message))" }
    Cerrar-Paneles
}

# Toda la app con las sesiones de ejemplo (las mismas de la demo del Mac), para mirarlas y compararlas
function Recorrer-App {
    $env:NETDECK_DESKTOP_DEMO = '1'
    Abrir-App
    Guardar-Paso 'ver-principal'
    # El aviso de pegado ensena TODAS las lineas, tambien la primera vez que sale
    try {
        Set-Clipboard "show version`r`nreload"
        Pulsar 'PegarSeguro'
        Guardar-Paso 'ver-PegarSeguro'
        $caja = Buscar 'PegarSeguro_Texto'
        $valor = if ($caja) { $caja.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).Current.Value } else { '' }
        Comprobar ($valor.Contains('show version') -and $valor.Contains('reload')) 'el aviso de pegado ensena todas las lineas'
    } catch { Comprobar $false "recorrido: PegarSeguro ($($_.Exception.Message))" }
    Cerrar-Paneles
    foreach ($b in 'Nuevo', 'NuevaLocal', 'Macros', 'Tuneles', 'DividirTerminal', 'Llavero', 'BuscarTerminal', 'Espacios') {
        Visitar $b $b
    }
    foreach ($b in 'MultiExec', 'MostrarSesiones') {
        try { Pulsar $b; Guardar-Paso "ver-$b"; Pulsar $b } catch { Comprobar $false "recorrido: $b ($($_.Exception.Message))" }
    }
    foreach ($b in 'Botones', 'GestionarSesiones', 'ImportarSesiones', 'ListasEquipos') { Visitar $b $b }
    try {
        Pulsar 'NuevaSesion'
        Guardar-Paso 'ver-editor'
        $guardar = Buscar 'Editor_Guardar'
        Comprobar ($guardar -and -not $guardar.Current.IsOffscreen) '«Guardar» del editor se ve sin desplazarse'
        Pulsar 'Editor_MasOpciones'
        Guardar-Paso 'ver-editor-mas-opciones'
    } catch { Comprobar $false "recorrido: editor de sesion ($($_.Exception.Message))" }
    Cerrar-Paneles
    Visitar 'Ajustes' 'menu-ajustes'
    foreach ($seccion in 'contrasenas', 'sesiones', 'listas', 'temas', 'fuentes', 'resaltado', 'botones', 'registro', 'terminal', 'general') {
        try {
            if (!(Buscar "Ajustes_Seccion_$seccion" 1)) { Abrir-Ajustes }
            Pulsar "Ajustes_Seccion_$seccion"
            Guardar-Paso "ver-ajustes-$seccion"
        } catch { Comprobar $false "recorrido: ajustes $seccion ($($_.Exception.Message))" }
    }
    Cerrar-Paneles
    Cerrar-App
    Remove-Item Env:NETDECK_DESKTOP_DEMO
}

# (valor de prueba de este script; la credencial se borra al acabar)
$nombrePrueba = 'prueba-interfaz'
$valorPrueba = 'Prueba1234'

try {
    cmdkey.exe "/delete:netdeck:$nombrePrueba" | Out-Null
    Abrir-App
    Guardar-Paso 'primera-vez'
    # El asistente tapa toda la ventana: ni iconos ni terminal detras, y Esc no lo cierra
    Comprobar ([bool](Buscar 'Asistente_Paso' 5)) 'la primera vez sale el asistente'
    Comprobar (-not (Buscar 'Ajustes' 1)) 'con el asistente no estan los iconos de la barra'
    [void][NetDeck.Escritorio]::SetForegroundWindow($script:app.MainWindowHandle)
    [System.Windows.Forms.SendKeys]::SendWait('{ESC}')
    Comprobar ([bool](Buscar 'Asistente_Paso' 2)) 'Esc no cierra el asistente'
    for ($i = 2; $i -le 8 -and (Buscar 'Asistente_Siguiente' 3); $i++) {
        Pulsar 'Asistente_Siguiente'
        Guardar-Paso "asistente-$i"
    }
    $equipo = Buscar 'Asistente_Equipo' 3
    Comprobar ([bool]$equipo) 'se llega al paso de la primera sesion'
    if ($equipo) {
        Escribir (Buscar 'Asistente_Nombre') 'core-01'
        Escribir $equipo '192.0.2.10'
        Pulsar 'Asistente_Crear'
        Guardar-Paso 'asistente-listo'
        Comprobar ([bool](Buscar 'Asistente_Empezar' 5)) 'tras crear la sesion sale «Todo listo»'
        Pulsar 'Asistente_Empezar'
    } elseif (Buscar 'Asistente_OmitirTodo' 3) { Pulsar 'Asistente_OmitirTodo' }
    Guardar-Paso 'ventana-principal'
    Comprobar ([bool](Buscar 'Ajustes' 5)) 'al terminar aparece la ventana normal'

    Abrir-Ajustes
    Pulsar 'Ajustes_Seccion_contrasenas'
    Guardar-Paso 'ajustes-contrasenas'
    Pulsar 'Contrasenas_Nueva'
    Guardar-Paso 'formulario-vacio'

    $nombre = Buscar 'Llavero_Nombre'
    if (!$nombre) { throw 'No se ve el formulario de la credencial' }
    Escribir $nombre $nombrePrueba
    $cajas = Cajas-Clave
    Comprobar ($cajas.Count -eq 2) "el formulario tiene dos cajas de contrasena (hay $($cajas.Count))"
    Escribir $cajas[0] $valorPrueba
    Guardar-Paso 'sin-repetir'
    Comprobar (-not (Buscar 'Llavero_Guardar').Current.IsEnabled) 'sin repetir la contrasena «Guardar» esta apagado'
    $falta = Buscar 'Llavero_Falta' 3
    Comprobar ([bool]($falta -and $falta.Current.Name -match 'segunda caja')) 'y el formulario dice que falta repetirla'
    Escribir $cajas[1] $valorPrueba
    Guardar-Paso 'relleno'
    $activo = (Buscar 'Llavero_Guardar').Current.IsEnabled
    Comprobar $activo '«Guardar» se activa con el formulario relleno'
    if ($activo) { Pulsar 'Llavero_Guardar' }
    Start-Sleep -Seconds 3
    Guardar-Paso 'tras-guardar'
    Comprobar (Credencial-Guardada $nombrePrueba) 'la credencial queda en el Administrador de credenciales'
    if (Buscar 'Llavero_Predeterminada' 3) {
        Pulsar 'Llavero_Predeterminada'
        Guardar-Paso 'hecha-predeterminada'
        Comprobar (-not (Buscar 'Llavero_Predeterminada' 1)) '«Usar como predeterminada» desaparece al pulsarlo'
    } else { Comprobar $false 'tras crearla se ofrece usarla como predeterminada' }

    # ¿Sale despues en la app? Cerrar, abrir de nuevo y mirar la lista de Ajustes -> Contrasenas
    Cerrar-App
    Abrir-App
    if (Buscar 'Asistente_OmitirTodo' 3) { Pulsar 'Asistente_OmitirTodo' }
    Abrir-Ajustes
    Pulsar 'Ajustes_Seccion_contrasenas'
    Guardar-Paso 'al-volver-a-abrir'
    Pulsar 'Contrasenas_Nueva'
    $lista = Buscar 'Llavero_Lista'
    if ($lista) {
        $abrir = $null
        if ($lista.TryGetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern, [ref]$abrir)) { $abrir.Expand() }
        Guardar-Paso 'lista-de-credenciales'
        $enLista = Todos (New-Object System.Windows.Automation.PropertyCondition($AE::NameProperty, $nombrePrueba)) | Select-Object -First 1
        Comprobar ([bool]$enLista) 'la credencial sale en la lista al volver a abrir la app'
    } else { Comprobar $false 'se ve la lista de credenciales' }
    Cerrar-App
    Recorrer-App
} catch {
    Guardar-Paso 'error'
    $script:fallos += $_.Exception.Message
    Write-Host "FALLA $($_.Exception.Message)"
} finally {
    Cerrar-App
    cmdkey.exe "/delete:netdeck:$nombrePrueba" | Out-Null
    Get-ChildItem $env:NETDECK_HOME -Recurse -File -Include '*.log' -ErrorAction SilentlyContinue |
        ForEach-Object { Copy-Item $_.FullName (Join-Path $Salida $_.Name) -Force }
}
if ($script:fallos.Count) { Write-Host "$($script:fallos.Count) fallos: $($script:fallos -join '; ')"; exit 1 }
Write-Host 'Interfaz: todo bien'
exit 0
