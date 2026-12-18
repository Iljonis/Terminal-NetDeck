import Foundation

/// Dónde guardan los ajustes simples (tema, fuentes, idioma, «el asistente ya se vio»…). En macOS, donde siempre:
/// `UserDefaults.standard`. En Windows, `UserDefaults.standard` escribe en `%LOCALAPPDATA%\NetDeckWindows.exe.plist`
/// aunque `NETDECK_HOME` apunte a otra carpeta: la versión portable perdía sus ajustes al moverla y una instalación
/// posterior heredaba los suyos. Con `NETDECK_HOME` (la portable, la demo y los tests) van a un `ajustes.plist` dentro
/// de esa carpeta, junto a lo demás.
public enum AppDefaults {
    nonisolated(unsafe) public static let shared: UserDefaults = make(portableHome: portableHome)

    #if os(Windows)
    private static var portableHome: String? { ProcessInfo.processInfo.environment["NETDECK_HOME"] }
    #else
    private static var portableHome: String? { nil }
    #endif

    /// `home` vacío o nil: el almacén del sistema. Si no, el archivo de ajustes de esa carpeta (con nil si no se puede
    /// crear, el del sistema: mejor eso que perder los ajustes).
    static func make(portableHome home: String?, file: URL? = nil) -> UserDefaults {
        guard let file = file ?? (home?.isEmpty == false ? AppPaths.support.appendingPathComponent("ajustes.plist") : nil) else {
            return .standard
        }
        return FileDefaults(file: file) ?? .standard
    }
}

/// Un `UserDefaults` que guarda en un plist suyo. Cubre lo que usa la app (valores simples, listas de textos).
final class FileDefaults: UserDefaults {
    private let file: URL
    private let lock = NSLock()
    private var values: [String: Any]

    init?(file: URL) {
        self.file = file
        let data = try? Data(contentsOf: file)
        values = data.flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] } ?? [:]
        super.init(suiteName: nil)
    }

    private func read<T>(_ body: ([String: Any]) -> T) -> T { lock.lock(); defer { lock.unlock() }; return body(values) }

    private func change(_ body: (inout [String: Any]) -> Void) {
        lock.lock()
        body(&values)
        let snapshot = values
        lock.unlock()
        save(snapshot)
    }

    private func save(_ snapshot: [String: Any]) {
        guard let data = try? PropertyListSerialization.data(fromPropertyList: snapshot, format: .xml, options: 0) else { return }
        AppPaths.ensure(file.deletingLastPathComponent())
        try? data.write(to: file, options: .atomic)
    }

    override func object(forKey key: String) -> Any? { read { $0[key] } }
    override func set(_ value: Any?, forKey key: String) { change { $0[key] = value } }
    override func removeObject(forKey key: String) { change { $0[key] = nil } }
    override func set(_ value: Bool, forKey key: String) { set(value as Any, forKey: key) }
    override func set(_ value: Int, forKey key: String) { set(value as Any, forKey: key) }
    override func set(_ value: Double, forKey key: String) { set(value as Any, forKey: key) }
    override func set(_ value: Float, forKey key: String) { set(value as Any, forKey: key) }
    override func set(_ url: URL?, forKey key: String) { set(url?.absoluteString as Any?, forKey: key) }

    override func string(forKey key: String) -> String? { object(forKey: key) as? String }
    override func array(forKey key: String) -> [Any]? { object(forKey: key) as? [Any] }
    override func stringArray(forKey key: String) -> [String]? { object(forKey: key) as? [String] }
    override func dictionary(forKey key: String) -> [String: Any]? { object(forKey: key) as? [String: Any] }
    override func data(forKey key: String) -> Data? { object(forKey: key) as? Data }
    override func bool(forKey key: String) -> Bool {
        switch object(forKey: key) {
        case let v as Bool: v
        case let v as NSNumber: v.boolValue
        case let v as String: ["true", "yes", "1"].contains(v.lowercased())
        default: false
        }
    }
    override func integer(forKey key: String) -> Int { (object(forKey: key) as? NSNumber)?.intValue ?? 0 }
    override func double(forKey key: String) -> Double { (object(forKey: key) as? NSNumber)?.doubleValue ?? 0 }
    override func float(forKey key: String) -> Float { (object(forKey: key) as? NSNumber)?.floatValue ?? 0 }
    override func url(forKey key: String) -> URL? { string(forKey: key).flatMap(URL.init(string:)) }

    override func synchronize() -> Bool { save(read { $0 }); return true }
    override func dictionaryRepresentation() -> [String: Any] { read { $0 } }
}
