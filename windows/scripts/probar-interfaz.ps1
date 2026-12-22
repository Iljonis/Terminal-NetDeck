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
. (Join-Path $PSScriptRoot 'interfaz-comun.ps1')

$env:NETDECK_HOME = Join-Path $env:TEMP ('netdeck-interfaz-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force $env:NETDECK_HOME | Out-Null

# El engranaje de la barra abre un menu; la primera opcion es «Ajustes…»
function Abrir-Ajustes {
    Pulsar 'Ajustes'
    $boton = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button)
    $opcion = @(Todos $boton | Where-Object { $_.Current.Name -match '^(Ajustes|Settings)\W$' }) | Select-Object -First 1
    if (!$opcion) { Guardar-Paso 'no-esta-la-opcion-Ajustes'; throw 'El menu del engranaje no tiene Ajustes' }
    $opcion.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Start-Sleep -Seconds 1
}

# Escribe como una persona: foco y teclado (asi salta textChanged / passwordChanged, que es lo que activa «Guardar»).
# Espera a que la caja tenga el texto entero (con un tiempo fijo, si la app se paraba, el resto caia en la caja siguiente) y
# apunta la pausa mas larga y en que letras: tres veces se corto al acabar la primera palabra («tu.»).
function Escribir($elemento, [string]$texto) {
    [void][NetDeck.Escritorio]::SetForegroundWindow($script:app.MainWindowHandle)
    $elemento.SetFocus()
    Start-Sleep -Milliseconds 400
    $reloj = [System.Diagnostics.Stopwatch]::StartNew()
    [System.Windows.Forms.SendKeys]::SendWait($texto)
    if (!$elemento.Current.IsPassword) {          # (el texto de una contrasena no se puede leer)
        $caja = $elemento.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
        $visto = ''; $ultimo = 0; $pausa = 0; $tramo = ''
        while ($visto -cne $texto -and $reloj.ElapsedMilliseconds -lt 5000) {
            $ahora = $caja.Current.Value
            if ($ahora -cne $visto) {
                $t = $reloj.ElapsedMilliseconds
                if ($t - $ultimo -gt $pausa) { $pausa = $t - $ultimo; $tramo = "de «$visto» a «$ahora»" }
                $visto = $ahora; $ultimo = $t
            }
            Start-Sleep -Milliseconds 10
        }
        Comprobar ($visto -ceq $texto) "«$texto» entra entero en su caja (hay «$visto»; pausa mas larga: $pausa ms, $tramo)"
    }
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
    # (sin pestanas sale la portada, como en el Mac: el resto del recorrido necesita una terminal)
    Pulsar 'NuevaLocal'
    Start-Sleep -Seconds 2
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

# Teclear y guardar con un tema que brilla: la capa del brillo de los paneles no debe retrasar lo que se escribe. Deja
# capturas del campo con foco y de una lista desplazada, para mirar que el brillo sigue a su control.
function Teclear-Con-Brillo {
    Abrir-App
    if (Buscar 'Asistente_OmitirTodo' 3) { Pulsar 'Asistente_OmitirTodo' }
    Abrir-Ajustes
    Pulsar 'Ajustes_Seccion_temas'
    Pulsar 'Tema_netdeck-cyberpunk'
    Guardar-Paso 'brillo-tema'
    Pulsar 'Ajustes_Seccion_terminal'
    $desplazable = New-Object System.Windows.Automation.PropertyCondition($AE::IsScrollPatternAvailableProperty, $true)
    foreach ($lista in @(Todos $desplazable)) {
        $barra = $lista.GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern)
        if ($barra.Current.VerticallyScrollable) { $barra.SetScrollPercent(-1, 40) }
    }
    Start-Sleep -Seconds 1
    Guardar-Paso 'brillo-lista-desplazada'
    Pulsar 'Ajustes_Seccion_contrasenas'
    Pulsar 'Contrasenas_Nueva'
    Escribir (Buscar 'Llavero_Usuario') 'tu.usuario'
    Guardar-Paso 'brillo-campo-con-foco'
    Escribir (Buscar 'Llavero_Nombre') $nombreBrillo
    $cajas = Cajas-Clave
    Escribir $cajas[0] $valorPrueba
    Escribir $cajas[1] $valorPrueba
    Guardar-Paso 'brillo-relleno'
    $activo = (Buscar 'Llavero_Guardar').Current.IsEnabled
    Comprobar $activo 'con un tema que brilla, «Guardar» se activa'
    if ($activo) { Pulsar 'Llavero_Guardar' }
    Start-Sleep -Seconds 3
    Guardar-Paso 'brillo-tras-guardar'
    Comprobar (Credencial-Guardada $nombreBrillo) 'con un tema que brilla, la credencial queda guardada'
    Cerrar-App
}

# (valor de prueba de este script; la credencial se borra al acabar)
$nombrePrueba = 'prueba-interfaz'
$nombreBrillo = 'prueba-brillo'
$valorPrueba = 'Prueba1234'

# La portable tal cual, sin NETDECK_HOME: las rutas que se enseñan son las de «datos», no unas que parecen del usuario
function Ver-Portable {
    $marcador = Join-Path (Split-Path -Parent $Exe) 'NetDeck.portable'
    if (!(Test-Path -LiteralPath $marcador)) { return }
    $antes = $env:NETDECK_HOME
    Remove-Item Env:NETDECK_HOME
    try {
        Abrir-App
        if (Buscar 'Asistente_OmitirTodo' 3) { Pulsar 'Asistente_OmitirTodo' }
        Pulsar 'Botones'
        Guardar-Paso 'ver-portable-botones'
        $texto = New-Object System.Windows.Automation.PropertyCondition($AE::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
        $rutas = @(Todos $texto | ForEach-Object { $_.Current.Name } | Where-Object { $_ -match 'botones\.txt$' })
        Comprobar ([bool]($rutas | Where-Object { $_ -like 'datos/*' })) "en la portable, botones.txt sale en datos ($($rutas -join ' | '))"
        Cerrar-App
    } finally { $env:NETDECK_HOME = $antes }
}

# Los tuneles y el explorador SFTP no tienen pestana donde preguntar: la contrasena la pide una ventana de NetDeckAskpass.exe,
# como el cuadro del Mac. Se lanza como lo hace ssh: la pregunta, en el argumento; la respuesta, por su salida. Se contesta con
# el teclado: de los controles clasicos de Windows, UI Automation solo dice aqui que estan.
function Preguntar-En-Ventana {
    $info = New-Object System.Diagnostics.ProcessStartInfo (Join-Path (Split-Path -Parent $Exe) 'NetDeckAskpass.exe'), '"tu.usuario@192.0.2.1''s password: "'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.EnvironmentVariables['NETDECK_ASKPASS'] = '1'
    $info.EnvironmentVariables['NETDECK_ASKPASS_WINDOW'] = '1'
    $info.EnvironmentVariables['NETDECK_ASKPASS_LANGUAGE'] = 'es'                  # (el Windows de GitHub esta en ingles)
    $info.EnvironmentVariables['NETDECK_SESSION'] = [guid]::NewGuid().ToString()
    $script:app = [System.Diagnostics.Process]::Start($info)
    $casilla = Buscar '100' 20
    $script:app.Refresh()
    if (!$casilla) { Guardar-Paso 'no-esta-la-ventana-del-askpass'; throw 'NetDeckAskpass.exe no abre su ventana' }
    [void][NetDeck.Escritorio]::SetForegroundWindow($script:app.MainWindowHandle)
    return $casilla
}

function Ver-Askpass {
    $casilla = Preguntar-En-Ventana
    Guardar-Paso 'ver-askpass'
    $aceptar = (Buscar '1').Current.Name
    Comprobar ($aceptar -eq 'Aceptar') "la ventana del askpass habla el idioma de la app («$aceptar»)"
    # (EM_GETPASSWORDCHAR: lo que pinta en vez de cada letra; 0, si se lee lo escrito)
    $tapa = [NetDeck.Escritorio]::SendMessage([IntPtr]$casilla.Current.NativeWindowHandle, 0xD2, [IntPtr]::Zero, [IntPtr]::Zero)
    Comprobar ($tapa -ne [IntPtr]::Zero) 'la ventana del askpass no ensena lo que se escribe'
    [System.Windows.Forms.SendKeys]::SendWait("$valorPrueba{ENTER}")
    for ($i = 0; $i -lt 30 -and (Buscar '100' 0); $i++) { Start-Sleep -Milliseconds 200 }
    Guardar-Paso 'ver-askpass-guardar'
    [System.Windows.Forms.SendKeys]::SendWait('{ESC}')                             # (no guardarla)
    $termina = $script:app.WaitForExit(15000)
    $salida = if ($termina) { $script:app.StandardOutput.ReadToEnd() } else { '' }
    Comprobar ($termina -and $script:app.ExitCode -eq 0 -and $salida -ceq "$valorPrueba`n") 'y lo escrito llega a ssh'
    Cerrar-App

    [void](Preguntar-En-Ventana)
    [System.Windows.Forms.SendKeys]::SendWait('{ESC}')
    $termina = $script:app.WaitForExit(15000)
    Comprobar ($termina -and $script:app.ExitCode -eq 1 -and !$script:app.StandardOutput.ReadToEnd()) 'Esc en la ventana del askpass cancela sin dar nada a ssh'
    Cerrar-App
}

try {
    cmdkey.exe "/delete:netdeck:$nombrePrueba" | Out-Null
    cmdkey.exe "/delete:netdeck:$nombreBrillo" | Out-Null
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
    # (una credencial nueva pide su usuario habitual; el nombre es opcional)
    $sinUsuario = Buscar 'Llavero_Falta' 3
    Comprobar ([bool]($sinUsuario -and $sinUsuario.Current.Name -match 'escribe el usuario')) 'una credencial nueva sin usuario dice que falta el usuario'
    Escribir (Buscar 'Llavero_Usuario') 'tu.usuario'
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
    Ver-Portable
    Ver-Askpass
    Teclear-Con-Brillo
} catch {
    Guardar-Paso 'error'
    $script:fallos += $_.Exception.Message
    Write-Host "FALLA $($_.Exception.Message)"
} finally {
    Cerrar-App
    cmdkey.exe "/delete:netdeck:$nombrePrueba" | Out-Null
    cmdkey.exe "/delete:netdeck:$nombreBrillo" | Out-Null
    Get-ChildItem $env:NETDECK_HOME -Recurse -File -Include '*.log' -ErrorAction SilentlyContinue |
        ForEach-Object { Copy-Item $_.FullName (Join-Path $Salida $_.Name) -Force }
}
if ($script:fallos.Count) { Write-Host "$($script:fallos.Count) fallos: $($script:fallos -join '; ')"; exit 1 }
Write-Host 'Interfaz: todo bien'
exit 0
