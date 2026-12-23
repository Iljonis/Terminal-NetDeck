#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// abiertas.json en disco: lo leen y lo escriben las dos apps.
public struct OpenTabsStore: Sendable {
    public let url: URL

    public init(url: URL = OpenTabsStore.defaultURL) { self.url = url }

    public static var defaultURL: URL { AppPaths.support.appendingPathComponent("abiertas.json") }

    /// Lo guardado, sin las pestañas a este mismo equipo (127.x/localhost).
    public func read() -> OpenWindows {
        guard let data = try? Data(contentsOf: url) else { return OpenWindows() }
        guard let all = OpenWindows.decode(data) else {
            ErrorLog.warning("pestañas", "abiertas.json no se puede leer: no se reabre nada")
            return OpenWindows()
        }
        let kept = all.withoutLoopback()
        if kept.tabs.count != all.tabs.count {
            DebugLog.log("app", "no reabro \(all.tabs.count - kept.tabs.count) a este mismo equipo (127.x/localhost)")
        }
        return kept
    }

    /// Escritura atómica y sólo para ti. Sin nada que guardar, se quita el archivo, salvo con `keepingIfEmpty` (lo de
    /// la última vez aún no se ha reabierto).
    public func save(_ windows: OpenWindows, keepingIfEmpty: Bool) {
        guard !windows.isEmpty else {
            if !keepingIfEmpty { try? FileManager.default.removeItem(at: url) }
            return
        }
        AppPaths.ensure(url.deletingLastPathComponent())
        do {
            try windows.encoded().write(to: url, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            ErrorLog.error("pestañas", "no se han podido guardar las pestañas abiertas: \(error.localizedDescription)")
        }
    }

    /// Varias copias de la app comparten el archivo (Windows): leer, cambiar lo propio y escribir, sin pisarse.
    public func update(owner: String, with mine: [OpenWindows.Window], keepingClosed: Bool,
                       isAlive: (String) -> Bool) {
        locked {
            let now = read().replacing(owner: owner, with: OpenWindows(windows: mine).withoutLoopback().windows,
                                       keepingClosed: keepingClosed, isAlive: isAlive)
            save(now, keepingIfEmpty: false)
        }
    }

    private func locked(_ body: () -> Void) {
        #if os(Windows)
        AppPaths.ensure(url.deletingLastPathComponent())
        let lock = FileLock.acquire(url.path + ".candado")
        defer { if let lock { FileLock.release(lock) } }
        #endif
        body()
    }

    // MARK: - reabrir sin preguntar (tras actualizar)

    private var reopenMark: URL { url.deletingLastPathComponent().appendingPathComponent("reabrir") }
    /// Lo que puede tardar en volver a arrancar; una marca más vieja no cuenta.
    private static let reopenWindow: TimeInterval = 15 * 60

    public func requestReopen(now: Date = Date()) {
        AppPaths.ensure(url.deletingLastPathComponent())
        try? Data(String(now.timeIntervalSince1970).utf8).write(to: reopenMark, options: .atomic)
    }

    /// Si se pidió hace poco; la marca se gasta al mirarla.
    public func consumeReopenRequest(now: Date = Date()) -> Bool {
        guard let text = try? String(contentsOf: reopenMark, encoding: .utf8) else { return false }
        try? FileManager.default.removeItem(at: reopenMark)
        guard let asked = TimeInterval(text) else { return false }
        return now.timeIntervalSince1970 - asked < Self.reopenWindow
    }
}

/// Dónde quedó la ventana principal al cerrarla (Windows; en el Mac lo recuerda el sistema).
public struct SavedPlacement: Codable, Equatable, Sendable {
    public var frame: CGRect
    public var maximized: Bool

    public init(frame: CGRect, maximized: Bool) {
        self.frame = frame
        self.maximized = maximized
    }

    public static var defaultURL: URL { AppPaths.support.appendingPathComponent("ventana.json") }

    public static func read(from url: URL = SavedPlacement.defaultURL) -> SavedPlacement? {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(SavedPlacement.self, from: $0) }
    }

    public func write(to url: URL = SavedPlacement.defaultURL) {
        AppPaths.ensure(url.deletingLastPathComponent())
        try? JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
