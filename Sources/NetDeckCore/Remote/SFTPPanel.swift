import Foundation

/// El explorador SFTP al lado del terminal ssh de una pestaña: la misma ruta que el terminal (alias del ssh_config,
/// usuario, equipo, puerto, saltos «-J» o los del ProxyJump del alias, y la sesión, para la contraseña con nombre),
/// sólo que con el subsistema «sftp». La «-F» y la conexión compartida al último salto se añaden al conectar, como en
/// la pestaña (`sftpSubsystemCommand(sharing:configFile:)`): así se reutiliza el ControlMaster del salto si existe.
public enum SFTPPanel {
    /// ¿Tiene sentido el panel en esta pestaña? Sólo en las ssh (ni telnet, ni la local, ni serie, ni sftp/ftp, que ya
    /// son el explorador).
    public static func offers(_ terminal: ConnectionRoute) -> Bool {
        !terminal.isLocal && terminal.transport == .ssh
    }

    /// ¿La pestaña es un explorador? Las SFTP y FTP: lo que se ve es el explorador gráfico (con el panel local al
    /// lado), no un terminal.
    public static func isBrowserTab(_ route: ConnectionRoute) -> Bool {
        route.transport == .sftp || route.transport == .ftp
    }

    /// ¿Tiene «Consola»? Sólo SFTP (la de `sftp`, que arranca la primera vez que se pide); FTP no tiene cliente.
    public static func offersConsole(_ route: ConnectionRoute) -> Bool {
        route.transport == .sftp
    }

    /// La ruta del explorador a partir de la del terminal. Error si el terminal no es ssh o llega por un salto «a
    /// mano» (el salto no deja reenviar: el explorador acabaría en el salto y no en el equipo).
    public static func route(for terminal: ConnectionRoute) throws -> ConnectionRoute {
        guard offers(terminal) else { throw RemoteError(L("El explorador lateral sólo está en las pestañas ssh")) }
        if terminal.thenCommand != nil || terminal.manualHop == true {
            throw RemoteError(L("El salto no deja reenviar (-J): el explorador lateral no puede llegar a «\(terminal.target.host)»"))
        }
        var r = terminal                    // (todo igual: alias, saltos, configJumps, usuario, puerto y sesión)
        r.transport = .sftp
        return r
    }

    /// Con qué se recuerda el panel de una pestaña: la sesión si viene de una; si no, usuario@equipo:puerto.
    public static func key(for terminal: ConnectionRoute) -> String {
        if let s = terminal.sessionName, !s.isEmpty { return "sesion:" + s }
        if let a = terminal.alias, !a.isEmpty { return "alias:" + a }
        let t = terminal.target
        return "equipo:\(t.user ?? "")@\(t.host):\(t.port ?? 22)"
    }
}

/// Visible y ancho del panel de una sesión.
public struct SFTPPanelLayout: Codable, Equatable, Sendable {
    public var visible: Bool
    public var width: Double

    public static let minWidth = 340.0
    public static let maxWidth = 900.0
    public static let defaultWidth = 440.0
    /// Lo mínimo que se le deja al terminal al lado.
    public static let minTerminal = 360.0

    public init(visible: Bool = false, width: Double = SFTPPanelLayout.defaultWidth) {
        self.visible = visible
        self.width = Self.clamp(width)
    }

    private enum CodingKeys: String, CodingKey { case visible = "visible", width = "ancho" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        visible = (try? c.decode(Bool.self, forKey: .visible)) ?? false
        width = Self.clamp((try? c.decode(Double.self, forKey: .width)) ?? Self.defaultWidth)
    }

    /// Entre el mínimo y el máximo; con `available` (el ancho de la pestaña), dejando sitio al terminal.
    public static func clamp(_ w: Double, available: Double? = nil) -> Double {
        var top = maxWidth
        if let available { top = min(top, max(minWidth, available - minTerminal)) }
        guard w.isFinite else { return defaultWidth }
        return min(max(w, minWidth), top)
    }
}

/// El reparto del ancho entre el panel local y el del servidor del explorador de dos paneles, sin dejar a ninguno por
/// debajo de su mínimo. En Windows, qué parte del ancho que queda a los dos se lleva el local al arrastrar el separador; en
/// el Mac el separador es el del `HSplitView` del sistema y de aquí salen sus mínimos.
public enum PaneSplit {
    /// Lo mínimo de cada panel (nombre, tamaño y fecha, y la barra de iconos).
    public static let minLocal = 280.0
    public static let minRemote = 380.0
    /// Mitad y mitad (al empezar y con doble clic en el separador).
    public static let fallback = 0.5

    /// La parte del local si su borde derecho está en `x` (desde el borde izquierdo de los paneles) y los dos paneles
    /// se reparten `usable` de ancho (sin contar el separador ni las flechas).
    public static func fraction(at x: Double, usable: Double) -> Double {
        guard x.isFinite, usable.isFinite, usable > 0 else { return fallback }
        return clamp(x / usable, usable: usable)
    }

    /// Entre lo que deja cada mínimo; si no hay sitio para los dos mínimos (ventana estrecha), mitad y mitad.
    public static func clamp(_ f: Double, usable: Double) -> Double {
        guard f.isFinite, usable.isFinite, usable >= minLocal + minRemote else { return fallback }
        return min(max(f, minLocal / usable), 1 - minRemote / usable)
    }

    /// Lo mínimo de cada panel con `usable` de ancho para los dos. Nunca más de la mitad: un `HSplitView` con mínimos que
    /// no caben se sale de la ventana y se corta por los lados.
    public static func minimums(usable: Double) -> (local: Double, remote: Double) {
        let half = max(0, (usable / 2).rounded(.down))
        return (min(minLocal, half), min(minRemote, half))
    }
}

/// Lo recordado de los paneles (un JSON pequeño con versión en la carpeta de la app, 0600; nunca en el ssh_config).
/// Si el archivo está roto, se empieza con lo de por defecto (y se guarda copia antes de sustituirlo); si es de una
/// versión que no se conoce o no se puede leer, también, pero no se sobrescribe.
public struct SFTPPanelStore: Sendable {
    public static let version = 1
    /// Como mucho tantas sesiones recordadas (las conexiones rápidas no lo hacen crecer sin fin).
    public static let maxEntries = 400

    public let url: URL
    public private(set) var layouts: [String: SFTPPanelLayout] = [:]
    /// false: es de otra versión o no se puede leer: se usa lo de por defecto sin tocar el archivo.
    public private(set) var writable = true
    private var corrupt = false

    /// El panel local del explorador de dos paneles: si se ve y la última carpeta usada con cada conexión.
    public private(set) var local = LocalPaneMemory()

    private struct Archivo: Codable {
        var version: Int
        var paneles: [String: SFTPPanelLayout]
        /// (desde la 1.2: los archivos anteriores no lo llevan y se lee como nil)
        var local: LocalPaneMemory?
    }

    public static var standard: URL { AppPaths.support.appendingPathComponent("panel-sftp.json") }

    public init(url: URL = SFTPPanelStore.standard) {
        self.url = url
        let text: String?
        do { text = try SafeFile.read(url) } catch {
            writable = false
            ErrorLog.warning("panel-sftp", "no se puede leer \(url.lastPathComponent): no se sobrescribe")
            return
        }
        guard let text else { return }
        struct Version: Decodable { var version: Int? }
        guard let v = try? JSONDecoder().decode(Version.self, from: Data(text.utf8)) else {
            corrupt = true
            ErrorLog.warning("panel-sftp", "\(url.lastPathComponent) roto: valores por defecto")
            return
        }
        guard v.version == Self.version else {
            writable = false
            ErrorLog.warning("panel-sftp", "\(url.lastPathComponent) de la versión \(v.version.map(String.init) ?? "?"): no se sobrescribe")
            return
        }
        if let a = try? JSONDecoder().decode(Archivo.self, from: Data(text.utf8)) {
            layouts = a.paneles
            local = a.local ?? LocalPaneMemory()
        } else { corrupt = true }
    }

    public func layout(for key: String) -> SFTPPanelLayout { layouts[key] ?? SFTPPanelLayout() }

    /// Guarda el de una sesión (si no ha cambiado, no escribe nada).
    public mutating func set(_ layout: SFTPPanelLayout, for key: String) throws {
        guard layouts[key] != layout else { return }
        layouts[key] = layout
        if layouts.count > Self.maxEntries {                // (fuera primero los ocultos)
            for k in layouts.keys.sorted() where layouts.count > Self.maxEntries && k != key && layouts[k]?.visible == false {
                layouts[k] = nil
            }
        }
        try save()
    }

    /// Ver u ocultar el panel local (en todas las conexiones).
    public mutating func setLocal(visible: Bool) throws {
        guard local.visible != visible else { return }
        local.visible = visible
        try save()
    }

    /// La carpeta local en la que se estaba con una conexión (la de su `SFTPPanel.key`).
    public func localFolder(for key: String) -> String? { local.folders[key] }

    public mutating func setLocalFolder(_ folder: String, for key: String) throws {
        guard local.folders[key] != folder else { return }
        local.folders[key] = folder
        if local.folders.count > Self.maxEntries, let drop = local.folders.keys.sorted().first(where: { $0 != key }) {
            local.folders[drop] = nil
        }
        try save()
    }

    private mutating func save() throws {
        guard writable else { return }
        AppPaths.ensure(url.deletingLastPathComponent())
        if corrupt {                                        // (el roto, apartado en .anterior/.original antes de sustituirlo)
            try SafeFile.backup(url)
            corrupt = false
        }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try enc.encode(Archivo(version: Self.version, paneles: layouts, local: local))
        try SafeFile.write(String(decoding: data, as: UTF8.self), to: url)
    }
}

/// Lo recordado del panel local (dentro de `panel-sftp.json`).
public struct LocalPaneMemory: Codable, Equatable, Sendable {
    /// Visible por defecto (se oculta con el botón «Panel local»).
    public var visible = true
    /// Clave de la conexión → carpeta (ruta del explorador, con «/»).
    public var folders: [String: String] = [:]

    public init(visible: Bool = true, folders: [String: String] = [:]) {
        self.visible = visible
        self.folders = folders
    }

    private enum CodingKeys: String, CodingKey { case visible = "visible", folders = "carpetas" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        visible = (try? c.decode(Bool.self, forKey: .visible)) ?? true
        folders = (try? c.decode([String: String].self, forKey: .folders)) ?? [:]
    }
}
