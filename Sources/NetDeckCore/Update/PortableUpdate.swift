#if os(Windows)
import Foundation
import WinSDK

/// La actualización de la versión portable de Windows (el autor, el 09-12: «si es portable haga un replace o algo
/// automático en vez de que sea manual»). El .zip ya descargado y comprobado con su sha256 (`UpdateChecker`) se
/// descomprime en una carpeta temporal y, tras el clic en «Actualizar ahora» y con la app ya cerrada, un script de
/// PowerShell sustituye la carpeta de la app por la nueva: aparta lo viejo, copia lo nuevo, conserva `datos` y
/// `NetDeck.portable`, deshace todo si algo falla y vuelve a abrir la app.
public enum PortableUpdate {
    /// Lo que la sustitución nunca toca de la carpeta de la app.
    static let preserved = [PortableMode.dataFolderName, PortableMode.markerName, ".actualizacion-anterior"]
    static let executableName = "NetDeckWindows.exe"

    /// La carpeta de esta app si es la portable (lleva `NetDeck.portable` junto al ejecutable); nil si está instalada.
    public static func appFolder() -> URL? {
        var ruta = [WCHAR](repeating: 0, count: 32768)
        let n = GetModuleFileNameW(nil, &ruta, DWORD(ruta.count))
        guard n > 0, Int(n) < ruta.count else { return nil }
        let carpeta = URL(fileURLWithPath: String(decoding: ruta.prefix(Int(n)), as: UTF16.self)).deletingLastPathComponent()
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
        let r: Int = "powershell.exe".withCString(encodedAs: UTF16.self) { file in
            "open".withCString(encodedAs: UTF16.self) { verb in
                parametros.withCString(encodedAs: UTF16.self) { args in
                    Int(bitPattern: ShellExecuteW(nil, verb, file, args, nil, SW_HIDE))
                }
            }
        }
        return r > 32
    }

    /// Los argumentos de powershell.exe en una línea (las rutas entre comillas: en Windows no pueden llevarlas).
    static func parameters(script: URL, process: Int, new nueva: URL, app: URL, open: Bool) throws -> String {
        let rutas = [ruta(script), ruta(nueva), ruta(app)]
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
    try { Wait-Process -Id $Proceso -Timeout 120 -ErrorAction Stop } catch { }
    if (Get-Process -Id $Proceso -ErrorAction SilentlyContinue) { Anotar 'la app no se ha cerrado: no se toca nada'; exit 1 }
    if (Test-Path -LiteralPath (Join-Path $copia 'completa')) { Remove-Item -LiteralPath $copia -Recurse -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $copia) { Anotar 'queda una copia anterior sin terminar: no se toca nada'; Abrir; exit 2 }
    if (-not (Test-Path -LiteralPath (Join-Path $Nueva 'NetDeckWindows.exe'))) { Anotar 'falta la version nueva'; Abrir; exit 3 }
    New-Item -ItemType Directory -Path $copia | Out-Null
    try {
        foreach ($i in @(Get-ChildItem -LiteralPath $App -Force)) {
            if ($guardar -contains $i.Name) { continue }
            Move-Item -LiteralPath $i.FullName -Destination (Join-Path $copia $i.Name)
        }
        foreach ($i in @(Get-ChildItem -LiteralPath $Nueva -Force)) {
            if ($guardar -contains $i.Name) { continue }
            Copy-Item -LiteralPath $i.FullName -Destination (Join-Path $App $i.Name) -Recurse -Force
        }
        New-Item -ItemType File -Path (Join-Path $copia 'completa') | Out-Null
        Remove-Item -LiteralPath $copia -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $Nueva -Recurse -Force -ErrorAction SilentlyContinue
        Anotar 'actualizada'
    } catch {
        Anotar ('fallo: ' + $_.Exception.Message + '; se deja como estaba')
        foreach ($i in @(Get-ChildItem -LiteralPath $App -Force)) {
            if ($guardar -contains $i.Name) { continue }
            Remove-Item -LiteralPath $i.FullName -Recurse -Force -ErrorAction SilentlyContinue
        }
        foreach ($i in @(Get-ChildItem -LiteralPath $copia -Force)) {
            Move-Item -LiteralPath $i.FullName -Destination (Join-Path $App $i.Name) -Force
        }
        Remove-Item -LiteralPath $copia -Recurse -Force -ErrorAction SilentlyContinue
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
        proceso.standardError = Pipe()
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
