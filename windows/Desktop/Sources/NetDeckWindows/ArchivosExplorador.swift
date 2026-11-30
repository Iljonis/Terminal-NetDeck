import Foundation
import WinSDK

/// Lo local del explorador SFTP/FTP en Windows: dónde y con qué nombre se guarda lo que se baja, y cómo se cuentan los
/// bytes en pantalla. (El Mac elige la carpeta con su panel y usa `ByteCountFormatter`.)
enum ArchivosExplorador {
    /// «Subiendo «a.txt» 40 % (1.2 MB / 3.0 MB)».
    static func progress(_ what: String, _ sent: Int64, _ total: Int64) -> String {
        total > 0 ? "\(what) \(min(100, sent * 100 / total)) % (\(human(sent)) / \(human(total)))"
                  : "\(what) \(human(sent))"
    }

    static func human(_ bytes: Int64) -> String {
        var value = Double(bytes)
        for unit in ["B", "KB", "MB", "GB"] {
            if value < 1024 || unit == "GB" {
                return unit == "B" ? "\(Int(value)) B" : String(format: "%.1f %@", value, unit)
            }
            value /= 1024
        }
        return "\(bytes) B"
    }

    /// Descargas del usuario (si Foundation no la sabe en Windows, `~/Downloads`).
    static var downloads: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Downloads")
    }

    /// El nombre remoto como nombre local seguro: el servidor decide ese texto, asi que nada de rutas ni de caracteres
    /// que Windows no admite («..\\..\\algo», «con:flujo»).
    static func localName(_ remote: String) -> String? {
        let cleaned = String(remote.map { "<>:\"/\\|?*".contains($0) || $0.isNewline || $0.asciiValue.map { $0 < 32 } == true ? "_" : $0 })
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return cleaned.isEmpty ? nil : cleaned
    }

    /// «Mostrar en Finder» del Mac: el Explorador de archivos con ese archivo o carpeta elegido.
    static func mostrarEnExplorador(_ url: URL) {
        let ruta = url.withUnsafeFileSystemRepresentation { $0.map { String(cString: $0) } } ?? url.path
        let parametros = Array("/select,\"\(ruta)\"".utf16) + [0]
        let explorador = Array("explorer.exe".utf16) + [0]
        _ = parametros.withUnsafeBufferPointer { parametros in
            explorador.withUnsafeBufferPointer { explorador in
                ShellExecuteW(nil, nil, explorador.baseAddress, parametros.baseAddress, nil, SW_SHOWNORMAL)
            }
        }
    }

    /// «a.txt», «a (2).txt»…: el primero libre.
    static func uniqueURL(_ url: URL) -> URL {
        var candidate = url
        var n = 2
        let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = url.deletingLastPathComponent().appendingPathComponent("\(base) (\(n))" + (ext.isEmpty ? "" : "." + ext))
            n += 1
        }
        return candidate
    }
}
