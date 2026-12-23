import Foundation

/// La versión portable de Windows (un .zip que se descomprime donde se quiera): si junto al ejecutable hay un archivo
/// `NetDeck.portable`, todo lo de la app (sesiones, botones, listas, copias, registros de depuración) va a la carpeta `datos`
/// de al lado, en vez de a %USERPROFILE% y %APPDATA%. La app de Windows lo aplica al arrancar con `NETDECK_HOME`, el mismo
/// mecanismo de la demo y de los tests: con él el `ssh_config` propio se pasa a ssh con `-F` y no se toca el de `~/.ssh`.
/// La lógica no depende de la plataforma, así que se prueba en macOS.
public enum PortableMode {
    public static let markerName = "NetDeck.portable"
    public static let dataFolderName = "datos"

    /// La carpeta de datos si `executableDirectory` lleva el archivo marcador; nil si no (instalación normal).
    public static func dataFolder(executableDirectory: URL,
                                  fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> URL? {
        guard fileExists(executableDirectory.appendingPathComponent(markerName).path) else { return nil }
        return executableDirectory.appendingPathComponent(dataFolderName, isDirectory: true)
    }

    /// `path` como «datos/…» si `home` es la carpeta de datos de la portable y la ruta está dentro; nil si no. En la portable
    /// la carpeta personal de la app es `datos`, y enseñarla como «~/AppData/…» parece la del usuario.
    public static func shownPath(_ path: String, home: URL,
                                 fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }) -> String? {
        guard home.lastPathComponent == dataFolderName,
              dataFolder(executableDirectory: home.deletingLastPathComponent(), fileExists: fileExists) != nil else { return nil }
        // (Windows escribe la misma carpeta con «\» o «/» y sin distinguir mayúsculas)
        let base = home.path.replacingOccurrences(of: "\\", with: "/")
        let ruta = path.replacingOccurrences(of: "\\", with: "/")
        guard ruta.lowercased() == base.lowercased() || ruta.lowercased().hasPrefix(base.lowercased() + "/") else { return nil }
        return dataFolderName + ruta.dropFirst(base.count)
    }
}
