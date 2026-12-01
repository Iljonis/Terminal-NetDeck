import Foundation
#if os(Windows)
import WinSDK
#endif

/// Las familias de letra que hay en Windows (el Mac lo pregunta a `NSFontManager`): las del registro, con un nombre
/// por estilo («Consolas Bold (TrueType)», «Cambria & Cambria Math (TrueType)»), y los archivos de la carpeta Fonts de
/// la app, que se cargan en privado al arrancar («JetBrainsMono[wght].ttf», «IBMPlexMono-Regular.ttf»).
public struct InstalledFonts: Sendable {
    private let registered: Set<String>
    private let files: Set<String>

    /// Las palabras de estilo que el registro pone tras la familia.
    static let styles: Set<String> = ["regular", "normal", "bold", "italic", "oblique", "light", "semilight", "medium",
                                      "semibold", "demibold", "extrabold", "ultrabold", "black", "heavy", "thin",
                                      "extralight", "ultralight", "condensed", "semicondensed"]

    public init(registry: [String], files: [String]) {
        registered = Set(registry.flatMap { nombre -> [String] in
            let sinTipo = nombre.range(of: " (", options: .backwards).map { String(nombre[..<$0.lowerBound]) } ?? nombre
            return sinTipo.components(separatedBy: " & ").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        })
        self.files = Set(files.map { archivo in
            let base = archivo.range(of: ".", options: .backwards).map { String(archivo[..<$0.lowerBound]) } ?? archivo
            let familia = base.split(separator: "[").first.map(String.init) ?? base
            return Self.compact(familia.split(separator: "-").first.map(String.init) ?? familia)
        })
    }

    /// Si `family` está: en el registro, sola o seguida de palabras de estilo, o entre los archivos de la app (por
    /// su nombre sin espacios ni signos).
    public func contains(_ family: String) -> Bool {
        let f = family.trimmingCharacters(in: .whitespaces).lowercased()
        guard !f.isEmpty else { return false }
        if files.contains(Self.compact(f)) { return true }
        return registered.contains { nombre in
            nombre == f || (nombre.hasPrefix(f + " ")
                && nombre.dropFirst(f.count + 1).split(separator: " ").allSatisfy { Self.styles.contains(String($0)) })
        }
    }

    /// Si se ha podido leer la lista del sistema (sin ella, mejor no avisar de nada).
    public var readSystem: Bool { !registered.isEmpty }

    private static func compact(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    #if os(Windows)
    /// Las de este Windows: las del sistema (HKLM), las del usuario (HKCU, Windows 10 1809 y posteriores) y las de
    /// `appFonts`. no verificado en Windows
    public static func windows(appFonts: URL?) -> InstalledFonts {
        let clave = "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\Fonts"
        let nombres = valueNames(HKEY_LOCAL_MACHINE, clave) + valueNames(HKEY_CURRENT_USER, clave)
        let archivos = appFonts.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        return InstalledFonts(registry: nombres, files: archivos.filter { a in [".ttf", ".otf"].contains { a.lowercased().hasSuffix($0) } })
    }

    /// Los nombres de los valores de una clave del registro (como `SerialLine._devicesFromRegistry`).
    private static func valueNames(_ raiz: HKEY?, _ ruta: String) -> [String] {
        var hKey: HKEY?
        let abierta = ruta.withCString(encodedAs: UTF16.self) {
            RegOpenKeyExW(raiz, $0, 0, DWORD(0x20019 /* KEY_READ */), &hKey)
        }
        guard abierta == 0, let key = hKey else { return [] }
        defer { RegCloseKey(key) }
        var out: [String] = []
        var index: DWORD = 0
        while true {
            var nombre = [WCHAR](repeating: 0, count: 512)
            var largo: DWORD = 512
            let r: LSTATUS = RegEnumValueW(key, index, &nombre, &largo, nil, nil, nil, nil)
            if r == 259 { break }   // ERROR_NO_MORE_ITEMS
            if r == 0 { out.append(String(decoding: nombre.prefix(Int(largo)), as: UTF16.self)) }
            index += 1
        }
        return out
    }
    #endif
}
