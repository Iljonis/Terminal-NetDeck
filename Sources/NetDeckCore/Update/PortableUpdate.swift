#if os(Windows)
import Foundation
import WinSDK

/// La actualización de la versión portable de Windows (el autor, el 09-12: «si es portable haga un replace o algo
/// automático en vez de que sea manual»). El .zip ya descargado y comprobado con su sha256 (`UpdateChecker`) se
/// descomprime en una carpeta temporal y, tras el clic en «Actualizar ahora» y con la app ya cerrada, un script de
/// PowerShell pone la versión nueva en la carpeta de la app: aparta los archivos de la anterior, copia los nuevos,
/// deshace todo si algo falla y vuelve a abrir la app. Sólo toca archivos de la app (los que trae la versión nueva y los
/// que `NetDeck.files` dice que trajo la anterior): lo que haya guardado ahí quien la usa se queda como está.
public enum PortableUpdate {
    /// Lo que la sustitución nunca toca de la carpeta de la app.
    static let preserved = [PortableMode.dataFolderName, PortableMode.markerName, ".actualizacion-anterior"]
    static let executableName = "NetDeckWindows.exe"

    /// El ejecutable de esta app.
    public static func executable() -> URL? {
        var ruta = [WCHAR](repeating: 0, count: 32768)
        let n = GetModuleFileNameW(nil, &ruta, DWORD(ruta.count))
        guard n > 0, Int(n) < ruta.count else { return nil }
        return URL(fileURLWithPath: String(decoding: ruta.prefix(Int(n)), as: UTF16.self))
    }

    /// La carpeta de esta app si es la portable (lleva `NetDeck.portable` junto al ejecutable); nil si está instalada.
    public static func appFolder() -> URL? {
        guard let carpeta = executable()?.deletingLastPathComponent() else { return nil }
        return PortableMode.dataFolder(executableDirectory: carpeta) == nil ? nil : carpeta
    }

    // MARK: - descomprimir y comprobar

    /// Descomprime el .zip junto a él y devuelve la carpeta con la versión nueva (la que lleva `NetDeckWindows.exe` y
    /// `NetDeck.portable`). Antes de descomprimir mira la lista: nada absoluto, con unidad ni con «..».
    public static func prepare(zip: URL) throws -> URL {
        let lista = try tar(["-tf", ruta(zip)])
        guard safeEntries(lista.split(whereSeparator: \.isNewline).map(String.init)) else {
            throw UpdateFailure(L("el .zip de la actualización trae rutas que salen de su carpeta"))
        }
        let destino = zip.deletingLastPathComponent().appendingPathComponent("nueva", isDirectory: true)
        try? FileManager.default.removeItem(at: destino)
        try FileManager.default.createDirectory(at: destino, withIntermediateDirectories: true)
        _ = try tar(["-xf", ruta(zip), "-C", ruta(destino)])
        guard let raiz = newVersionFolder(in: destino) else {
            throw UpdateFailure(L("el .zip de la actualización no es la versión portable de Terminal NetDeck"))
        }
        return raiz
    }

    /// Las rutas de un .zip que se pueden descomprimir sin salir de la carpeta destino.
    static func safeEntries(_ entries: [String]) -> Bool {
        guard !entries.isEmpty else { return false }
        return entries.allSatisfy { e in
            let partes = e.split(whereSeparator: { $0 == "/" || $0 == "\\" })
            return !e.hasPrefix("/") && !e.hasPrefix("\\") && !e.contains(":") && !partes.contains("..")
        }
    }

    /// La carpeta (la misma o una de primer nivel) que lleva el ejecutable y el marcador de la portable.
    static func newVersionFolder(in carpeta: URL) -> URL? {
        let hijas = (try? FileManager.default.contentsOfDirectory(at: carpeta, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
        return ([carpeta] + hijas).first { c in
            FileManager.default.fileExists(atPath: c.appendingPathComponent(executableName).path)
                && FileManager.default.fileExists(atPath: c.appendingPathComponent(PortableMode.markerName).path)
        }
    }

    // MARK: - sustituir (tras el clic y con la app cerrada)

    /// Deja el script en la carpeta temporal y lo lanza oculto; espera a que este proceso termine (la app se cierra justo
    /// después) para sustituir `app` por `nueva` y volver a abrirla. true si Windows lo ha lanzado.
    @discardableResult
    public static func launchReplacement(new nueva: URL, app: URL) throws -> Bool {
        let script = nueva.deletingLastPathComponent().appendingPathComponent("actualizar-portable.ps1")
        try Data(self.script.utf8).write(to: script, options: .atomic)
        let parametros = try parameters(script: script, process: Int(GetCurrentProcessId()), new: nueva, app: app, open: true)
        return launch(powershell, parametros, hidden: true) != nil
    }

    /// Abre un programa y devuelve su número de proceso; nil si Windows no lo ha lanzado. `locking`: el archivo bloqueado
    /// (`InstallerLock`) que sigue siéndolo mientras dure ese programa.
    static func launch(_ file: String, _ parameters: String, hidden: Bool = false, locking: URL? = nil) -> Int? {
        file.withCString(encodedAs: UTF16.self) { file in
            parameters.withCString(encodedAs: UTF16.self) { parameters in
                var info = SHELLEXECUTEINFOW()
                info.cbSize = DWORD(MemoryLayout<SHELLEXECUTEINFOW>.size)
                info.fMask = ULONG(SEE_MASK_NOCLOSEPROCESS)
                info.lpFile = file
                info.lpParameters = parameters
                info.nShow = hidden ? SW_HIDE : SW_SHOWNORMAL
                guard ShellExecuteExW(&info), let proceso = info.hProcess else { return nil }
                defer { CloseHandle(proceso) }
                if let locking { InstallerLock.shared.lend(locking, to: proceso) }
                return Int(GetProcessId(proceso))
            }
        }
    }

    /// El PowerShell de Windows, por su ruta (no el primero que aparezca en la búsqueda).
    static var powershell: String {
        let sistema = ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows"
        return sistema + "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe"
    }

    /// Los argumentos de powershell.exe en una línea (las rutas entre comillas: en Windows no pueden llevarlas).
    static func parameters(script: URL, process: Int, new nueva: URL, app: URL, open: Bool) throws -> String {
        // (una ruta acabada en «\» —la portable en la raíz de un USB— se comería la comilla de cierre)
        let rutas = [ruta(script), ruta(nueva), ruta(app)].map { $0.hasSuffix("\\") ? $0 + "." : $0 }
        guard rutas.allSatisfy({ !$0.contains("\"") && !$0.isEmpty }) else { throw UpdateFailure(L("ruta no válida")) }
        return "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"\(rutas[0])\" -Proceso \(process)"
            + " -Nueva \"\(rutas[1])\" -App \"\(rutas[2])\"" + (open ? "" : " -SinAbrir")
    }

    /// El script de la sustitución (sólo ASCII: PowerShell 5.1 lee como ANSI un .ps1 sin BOM). Deja un registro
    /// `actualizar.log` en la carpeta temporal.
    static let script = #"""
    param([int]$Proceso, [string]$Nueva, [string]$App, [switch]$SinAbrir)
    $ErrorActionPreference = 'Stop'
    $registro = Join-Path $PSScriptRoot 'actualizar.log'
    function Anotar($t) { Add-Content -LiteralPath $registro -Value ((Get-Date -Format s) + ' ' + $t) }
    $guardar = @('datos', 'NetDeck.portable', '.actualizacion-anterior')
    $copia = Join-Path $App '.actualizacion-anterior'
    $exe = Join-Path $App 'NetDeckWindows.exe'
    function Abrir { if (-not $SinAbrir) { Start-Process -FilePath $exe } }
    # una ruta relativa que no sale de la carpeta ni entra en lo que se conserva
    function Propia($r) {
        if (-not $r -or $r.Contains(':') -or $r.StartsWith('\') -or $r.StartsWith('/')) { return $false }
        $partes = $r.Split([char[]]@('\', '/'))
        if ($partes -contains '..' -or $partes -contains '.') { return $false }
        return -not ($guardar -contains $partes[0].TrimEnd([char[]]@(' ', '.')))
    }
    function Archivos($raiz, $rel) {
        $dir = if ($rel) { Join-Path $raiz $rel } else { $raiz }
        foreach ($i in @(Get-ChildItem -LiteralPath $dir -Force)) {
            $r = if ($rel) { Join-Path $rel $i.Name } else { $i.Name }
            if ($i.PSIsContainer) { Archivos $raiz $r } else { $r }
        }
    }
    function HacerCarpeta($f) { [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($f)) }
    # borra una copia ya completa. La marca 'completa' se va la ultima: si algo sigue en uso (otra ventana con la
    # version vieja), la proxima vez se sabe que esa copia sobra y no que quedo a medias
    function QuitarCopia {
        foreach ($i in @(Get-ChildItem -LiteralPath $copia -Force -ErrorAction SilentlyContinue)) {
            if ($i.Name -ne 'completa') { Remove-Item -LiteralPath $i.FullName -Recurse -Force -ErrorAction SilentlyContinue }
        }
        if (@(Get-ChildItem -LiteralPath $copia -Force -ErrorAction SilentlyContinue).Count -le 1) {
            Remove-Item -LiteralPath $copia -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    try { Wait-Process -Id $Proceso -Timeout 120 -ErrorAction Stop } catch { }
    if (Get-Process -Id $Proceso -ErrorAction SilentlyContinue) { Anotar 'la app no se ha cerrado: no se toca nada'; exit 1 }
    if (Test-Path -LiteralPath (Join-Path $copia 'completa')) { QuitarCopia }
    if (Test-Path -LiteralPath $copia) {
        if (Test-Path -LiteralPath (Join-Path $copia 'completa')) { Anotar 'la version anterior sigue en uso (otra ventana?): no se toca nada' }
        else { Anotar 'queda una copia anterior sin terminar: no se toca nada' }
        Abrir; exit 2
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Nueva 'NetDeckWindows.exe'))) { Anotar 'falta la version nueva'; Abrir; exit 3 }
    # lo que se ha movido y lo que se ha copiado: si algo falla, solo se deshace eso
    $apartados = New-Object System.Collections.Generic.List[string]
    $puestos = New-Object System.Collections.Generic.List[string]
    try {
        [void][IO.Directory]::CreateDirectory($copia)
        $nuevos = @(Archivos $Nueva '' | Where-Object { Propia $_ })
        $lista = Join-Path $App 'NetDeck.files'
        $viejos = @()
        if (Test-Path -LiteralPath $lista -PathType Leaf) {
            $viejos = @(Get-Content -LiteralPath $lista -Encoding UTF8 | Where-Object { Propia $_ })
        }
        foreach ($r in @(@($nuevos) + @($viejos) | Sort-Object -Unique)) {
            $f = Join-Path $App $r
            if (Test-Path -LiteralPath $f -PathType Container) {
                if ($nuevos -contains $r) { throw ('hay una carpeta donde va un archivo: ' + $r) }
                continue
            }
            if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { continue }
            $g = Join-Path $copia $r
            HacerCarpeta $g
            Move-Item -LiteralPath $f -Destination $g
            $apartados.Add($r)
        }
        foreach ($r in $nuevos) {
            $f = Join-Path $App $r
            HacerCarpeta $f
            $puestos.Add($r)
            Copy-Item -LiteralPath (Join-Path $Nueva $r) -Destination $f -Force
        }
        [IO.File]::WriteAllText((Join-Path $copia 'completa'), '')
        # las carpetas de la version anterior que se han quedado vacias
        foreach ($r in $apartados) {
            $d = [IO.Path]::GetDirectoryName($r)
            while ($d) {
                $p = Join-Path $App $d
                if ((Test-Path -LiteralPath $p -PathType Container) -and -not @(Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue)) {
                    Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
                }
                $d = [IO.Path]::GetDirectoryName($d)
            }
        }
        QuitarCopia
        Remove-Item -LiteralPath $Nueva -Recurse -Force -ErrorAction SilentlyContinue
        Anotar 'actualizada'
    } catch {
        Anotar ('fallo: ' + $_.Exception.Message + '; se deja como estaba')
        foreach ($r in $puestos) {
            $f = Join-Path $App $r
            if (Test-Path -LiteralPath $f -PathType Leaf) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
        }
        $pendientes = 0
        foreach ($r in $apartados) {
            try {
                $f = Join-Path $App $r
                HacerCarpeta $f
                Move-Item -LiteralPath (Join-Path $copia $r) -Destination $f -Force
            } catch { $pendientes++; Anotar ('sin devolver: ' + $r) }
        }
        # si algo no ha vuelto, su unica copia esta ahi: no se borra
        if ($pendientes -eq 0) { Remove-Item -LiteralPath $copia -Recurse -Force -ErrorAction SilentlyContinue }
    }
    Abrir
    """#

    // MARK: - utilidades

    /// La ruta con barras de Windows («C:\…»), como la esperan tar y PowerShell.
    static func ruta(_ url: URL) -> String {
        url.withUnsafeFileSystemRepresentation { $0.map { String(cString: $0) } } ?? url.path
    }

    /// El tar.exe de Windows (bsdtar, en System32 desde Windows 10 1803): la salida, o el error si no termina bien.
    @discardableResult
    static func tar(_ argumentos: [String]) throws -> String {
        let sistema = ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows"
        let proceso = Process()
        proceso.executableURL = URL(fileURLWithPath: sistema).appendingPathComponent("System32").appendingPathComponent("tar.exe")
        proceso.arguments = argumentos
        let salida = Pipe()
        proceso.standardOutput = salida
        proceso.standardError = FileHandle.nullDevice   // (sin leerlo, muchos errores llenarían la tubería)
        try proceso.run()
        let datos = salida.fileHandleForReading.readDataToEndOfFile()
        proceso.waitUntilExit()
        guard proceso.terminationStatus == 0 else {
            throw UpdateFailure(L("no se ha podido descomprimir la actualización (tar \(proceso.terminationStatus))"))
        }
        return String(decoding: datos, as: UTF8.self)
    }
}
#endif
