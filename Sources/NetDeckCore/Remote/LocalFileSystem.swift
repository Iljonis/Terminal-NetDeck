import Foundation
#if os(Windows)
import WinSDK
#endif

/// Las carpetas de este equipo vistas como un servidor más: el panel local del explorador de dos paneles (a la
/// izquierda, como en FileZilla). Con ella, el panel local es el mismo explorador que el remoto (migas, filtro,
/// ocultos, orden, carpeta nueva, renombrar, mover) y copiar entre los dos paneles es copiar entre dos
/// `RemoteFileSystem` (`TransferRun.bridge`).
///
/// Rutas: siempre con «/», como las remotas. En el Mac son las de siempre. En Windows, «/» es «Este equipo» (las
/// unidades), «/C:» es «C:\» y «/C:/Datos/cfg» es «C:\Datos\cfg»: así las migas, el padre y los nombres son los de
/// `RemotePath` en las dos apps.
///
/// Borrar desde el explorador (`RemoteOps.removeRecursively`) manda a la papelera, nunca borra del todo. `remove` sí
/// borra: lo usan los temporales «.part», el testigo de `SourceGuard` y la copia «.old» de un reemplazo.
public final class LocalFileSystem: RemoteFileSystem, @unchecked Sendable {
    public let label: String
    private let start: String?
    /// false en los tests: borrar no pasa por la papelera del usuario.
    public let usesTrash: Bool
    private let windows = LocalFileSystem.isWindows

    #if os(Windows)
    public static let isWindows = true
    #else
    public static let isWindows = false
    #endif

    public init(start: String? = nil, usesTrash: Bool = true) {
        label = Self.thisComputer
        self.usesTrash = usesTrash
        self.start = start
    }

    /// La carpeta en la que empieza: la última usada con esa conexión, si sigue ahí, o Descargas. (`@concurrent`, como
    /// `list`: una unidad de red caída tarda en contestar y la ventana no puede esperarla.)
    @concurrent public func startFolder() async -> String {
        if let start, Self.isFolder(start, windows: windows) { return start }
        return Self.virtual(Self.downloadsFolder().path, windows: windows)
    }

    /// «Este Mac» / «Este equipo».
    public static var thisComputer: String {
        #if os(Windows)
        L("Este equipo")
        #else
        L("Este Mac")
        #endif
    }

    /// Descargas del usuario (si Foundation no la sabe, la carpeta de inicio).
    public static func downloadsFolder() -> URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let d = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? home.appendingPathComponent("Downloads")
        return FileManager.default.fileExists(atPath: d.path) ? d : home
    }

    // MARK: rutas

    /// La ruta de este equipo para una ruta del explorador (nil: «/» en Windows, que no es una carpeta).
    public static func native(_ path: String, windows: Bool) -> String? {
        guard windows else { return path.isEmpty ? "/" : path }
        let parts = path.split(separator: "/").map(String.init)
        guard let drive = parts.first else { return nil }
        return drive + "\\" + parts.dropFirst().joined(separator: "\\")
    }

    /// La ruta del explorador para una de este equipo («C:\Datos\cfg» → «/C:/Datos/cfg»).
    public static func virtual(_ native: String, windows: Bool) -> String {
        guard windows else { return native }
        var p = native.replacingOccurrences(of: "\\", with: "/")
        if p.hasPrefix("/"), p.dropFirst().first?.isLetter == true, p.dropFirst(2).first == ":" { p.removeFirst() }
        let parts = p.split(separator: "/").map(String.init)
        return "/" + parts.joined(separator: "/")
    }

    /// Una ruta del explorador como se lee en pantalla: con `~` y, en Windows, «C:\Datos» en vez de «/C:/Datos».
    static func shown(_ path: String, windows: Bool) -> String { native(path, windows: windows).map(AppPaths.tilde) ?? thisComputer }

    /// La ruta del explorador para una escrita a mano (nil: no es entera). En Windows valen «C:\Datos», «C:/Datos», «/C:/Datos» y
    /// «/» («Este equipo»); no «C:Datos» ni una de red, que serían otra carpeta.
    static func typed(_ text: String, windows: Bool) -> String? {
        guard windows, text != "/" else { return text.hasPrefix("/") ? text : nil }
        return text.wholeMatch(of: /\/?[A-Za-z]:([\\\/].*)?/) == nil ? nil : virtual(text, windows: true)
    }

    /// Un nombre que se puede crear aquí: el de `RemotePath` y, en Windows, sin `< > : " \ | ? *`, sin acabar en
    /// punto o espacio y sin los reservados (CON, NUL, COM1…; un «a:b» crearía un flujo alternativo de «a»).
    public static func isValidName(_ name: String, windows: Bool = isWindows) -> Bool {
        guard RemotePath.isValidName(name) else { return false }
        guard windows else { return true }
        if name.contains(where: { "<>:\"\\|?*".contains($0) || $0.asciiValue.map { $0 < 32 } == true }) { return false }
        if name.hasSuffix(".") || name.hasSuffix(" ") { return false }
        let base = name.split(separator: ".", maxSplits: 1).first.map { $0.uppercased() } ?? ""
        let reserved = ["CON", "PRN", "AUX", "NUL"] + (1...9).flatMap { ["COM\($0)", "LPT\($0)"] }
        return !reserved.contains(base)
    }

    public func isValidName(_ name: String) -> Bool { Self.isValidName(name, windows: windows) }

    private func checkName(_ path: String) throws {
        let name = RemotePath.name(path)
        guard Self.isValidName(name, windows: windows) else { throw RemoteError(L("Nombre no válido: «\(name)»")) }
    }

    private func nativePath(_ path: String) throws -> String {
        // (en Windows, sin unidad delante sería una ruta relativa a la carpeta de la app, y una unidad entera ni se borra
        // ni se renombra: «Este equipo» no es una carpeta)
        guard let p = Self.native(path, windows: windows), !windows || (p.dropFirst().first == ":" && p.count > 3) else {
            throw RemoteError(L("Elige una carpeta"))
        }
        return p
    }

    static func isFolder(_ path: String, windows: Bool) -> Bool {
        guard let p = native(path, windows: windows) else { return windows }
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: p, isDirectory: &dir) && dir.boolValue
    }

    // MARK: RemoteFileSystem

    public func home() async throws -> String { Self.virtual(FileManager.default.homeDirectoryForCurrentUser.path, windows: windows) }

    @concurrent public func list(_ path: String) async throws -> [RemoteEntry] {
        guard let dir = Self.native(path, windows: windows) else { return Self.drives() }
        let fm = FileManager.default
        let names: [String]
        do { names = try fm.contentsOfDirectory(atPath: dir) } catch { throw Self.explain(error, RemotePath.name(path)) }
        return names.compactMap { name in
            let child = RemotePath.join(path, name)
            guard let native = Self.native(child, windows: windows) else { return nil }
            return Self.entry(name: name, path: child, native: native)
        }
    }

    /// Lo que se sabe de un archivo o carpeta, sin seguir enlaces (nil: ya no está).
    static func entry(name: String, path: String, native: String) -> RemoteEntry? {
        let fm = FileManager.default
        guard let a = try? fm.attributesOfItem(atPath: native) else { return nil }
        let type = a[.type] as? FileAttributeType
        let kind: RemoteEntry.Kind = switch type {
        case .typeDirectory?: .directory
        case .typeSymbolicLink?: .link
        case .typeRegular?: .file
        default: .other
        }
        var e = RemoteEntry(name: name, path: path, kind: kind,
                            size: kind == .file ? (a[.size] as? NSNumber)?.int64Value : nil,
                            permissions: (a[.posixPermissions] as? NSNumber).map { UInt32(truncating: $0) },
                            modified: a[.modificationDate] as? Date,
                            owner: a[.ownerAccountName] as? String, group: a[.groupOwnerAccountName] as? String)
        if kind == .link {
            var dir: ObjCBool = false
            e.linkToDirectory = fm.fileExists(atPath: native, isDirectory: &dir) && dir.boolValue
        }
        e.hidden = isHidden(native)
        return e
    }

    /// Windows: los marcados como ocultos o de sistema («desktop.ini», «NTUSER.DAT»). En el Mac basta el «.».
    static func isHidden(_ native: String) -> Bool {
        #if os(Windows)
        let attributes = native.withCString(encodedAs: UTF16.self) { GetFileAttributesW($0) }
        guard attributes != DWORD.max else { return false }       // (INVALID_FILE_ATTRIBUTES)
        return attributes & DWORD(FILE_ATTRIBUTE_HIDDEN | FILE_ATTRIBUTE_SYSTEM) != 0
        #else
        return false
        #endif
    }

    /// Windows: las unidades que hay («C:», «D:»…), como carpetas de «Este equipo».
    static func drives() -> [RemoteEntry] {
        "CDEFGHIJKLMNOPQRSTUVWXYZ".compactMap { letter in
            FileManager.default.fileExists(atPath: "\(letter):\\")
                ? RemoteEntry(name: "\(letter):", path: "/\(letter):", kind: .directory) : nil
        }
    }

    public func makeDirectory(_ path: String) async throws {
        try checkName(path)
        let p = try nativePath(path)
        do { try FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: false) } catch {
            throw Self.explain(error, RemotePath.name(path))
        }
    }

    public func remove(_ path: String, directory: Bool) async throws {
        let p = try nativePath(path)
        do { try FileManager.default.removeItem(atPath: p) } catch { throw Self.explain(error, RemotePath.name(path)) }
    }

    public var movesToTrash: Bool { usesTrash }

    @concurrent public func trash(_ path: String) async throws {
        guard usesTrash else { return try await remove(path, directory: true) }
        let p = try nativePath(path)
        #if os(Windows)
        var from = Array(p.utf16) + [0, 0]                  // (lista de rutas acabada en dos ceros)
        // (WANTNUKEWARNING: lo que no puede ir a la papelera —una unidad de red o USB, algo enorme— lo pregunta Windows antes
        // de borrarlo del todo; si ahí se dice que no, se queda y no es un error) // no verificado en Windows
        let (result, refused) = from.withUnsafeMutableBufferPointer { buffer in
            var op = SHFILEOPSTRUCTW()
            op.hwnd = GetForegroundWindow()
            op.wFunc = UINT(FO_DELETE)
            op.pFrom = UnsafePointer(buffer.baseAddress)
            op.fFlags = FILEOP_FLAGS(FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_WANTNUKEWARNING | FOF_SILENT | FOF_NOERRORUI)
            return (SHFileOperationW(&op), op.fAnyOperationsAborted.boolValue)
        }
        guard result == 0 || refused else { throw RemoteError(L("No se puede llevar a la papelera «\(RemotePath.name(path))»")) }
        #else
        do { try FileManager.default.trashItem(at: URL(fileURLWithPath: p), resultingItemURL: nil) } catch {
            throw Self.explain(error, RemotePath.name(path))
        }
        #endif
    }

    /// Nunca pisa, y lo rechaza el propio sistema (sin mirar antes): `renamex_np` con `RENAME_EXCL` en el Mac,
    /// `MoveFileExW` sin `MOVEFILE_REPLACE_EXISTING` (lo que hace `moveItem`) en Windows. Entre dos discos del Mac,
    /// `moveItem` (que copia y tampoco pisa).
    public var renameDoesNotOverwrite: Bool { true }

    public func rename(_ from: String, to: String) async throws {
        try checkName(to)
        let a = try nativePath(from), b = try nativePath(to)
        #if canImport(Darwin)
        if renamex_np(a, b, UInt32(RENAME_EXCL)) == 0 { return }
        let code = errno
        if code == EEXIST { throw RemoteError(L("Ya existe «\(RemotePath.name(to))»")) }
        guard code == EXDEV else { throw RemoteError("\(RemotePath.name(from)): \(String(cString: strerror(code)))") }
        #endif
        do { try FileManager.default.moveItem(atPath: a, toPath: b) } catch { throw Self.explain(error, RemotePath.name(from)) }
    }

    public func size(of path: String) async -> Int64? {
        guard let p = Self.native(path, windows: windows),
              let a = try? FileManager.default.attributesOfItem(atPath: p) else { return nil }
        return (a[.size] as? NSNumber)?.int64Value
    }

    public func openRead(_ path: String) async throws -> any RemoteReader {
        try LocalFileReader(url: URL(fileURLWithPath: try nativePath(path)))
    }

    /// Un archivo nuevo (0600, sin seguir enlaces ni pisar uno que exista).
    public func openWrite(_ path: String) async throws -> any RemoteWriter {
        try checkName(path)
        return try LocalNewFile(path: try nativePath(path))
    }

    public func close() async {}

    public func permissions(of path: String) async -> UInt32? {
        guard let p = Self.native(path, windows: windows),
              let a = try? FileManager.default.attributesOfItem(atPath: p) else { return nil }
        return (a[.posixPermissions] as? NSNumber).map { UInt32(truncating: $0) }
    }

    public func kind(of path: String) async -> RemoteEntry.Kind? { try? await lookup(path) }

    public func lookup(_ path: String) async throws -> RemoteEntry.Kind? {
        guard let p = Self.native(path, windows: windows) else { return .directory }
        do {
            let a = try FileManager.default.attributesOfItem(atPath: p)
            return switch a[.type] as? FileAttributeType {
            case .typeDirectory?: .directory
            case .typeSymbolicLink?: .link
            case .typeRegular?: .file
            default: .other
            }
        } catch {
            if (error as? CocoaError)?.code == .fileReadNoSuchFile || (error as? CocoaError)?.code == .fileNoSuchFile { return nil }
            throw Self.explain(error, RemotePath.name(path))
        }
    }

    public func setPermissions(_ mode: UInt32, of path: String) async throws {
        #if !os(Windows)
        let p = try nativePath(path)
        try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: mode)], ofItemAtPath: p)
        #endif
    }

    /// El error de Foundation en una línea («No existe…», «Sin permiso…»), con el nombre.
    static func explain(_ error: Error, _ name: String) -> RemoteError {
        switch (error as? CocoaError)?.code {
        case .fileReadNoSuchFile?, .fileNoSuchFile?: RemoteError(L("No existe «\(name)»"), missing: true)
        case .fileReadNoPermission?, .fileWriteNoPermission?: RemoteError(L("Sin permiso para «\(name)»"))
        case .fileWriteFileExists?: RemoteError(L("Ya existe «\(name)»"))
        default: RemoteError("\(name): \(error.localizedDescription)")
        }
    }
}

/// Un archivo nuevo de este equipo, escrito a trozos (lo abre `LocalFileSystem.openWrite`; el nombre definitivo lo
/// pone luego `AtomicRemoteWriter` con un `rename`).
final class LocalNewFile: RemoteWriter, @unchecked Sendable {
    private let path: String
    private let handle: FileHandle
    private let lock = NSLock()
    private var closed = false

    init(path: String) throws {
        self.path = path
        #if os(Windows)
        let fd = _windowsOpenExclNoFollow(path)
        #else
        let fd = open(path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        #endif
        guard fd >= 0 else { throw RemoteError(L("No se puede escribir «\(RemotePath.name(path.replacingOccurrences(of: "\\", with: "/")))»")) }
        handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    }

    func write(_ data: Data) async throws { try lock.withLock { try handle.write(contentsOf: data) } }

    func finish() async throws {
        try lock.withLock {
            guard !closed else { return }
            closed = true
            try handle.close()
        }
    }

    func abort() async {
        lock.withLock {
            if !closed { try? handle.close() }
            closed = true
            try? FileManager.default.removeItem(atPath: path)
        }
    }
}

extension RemoteFileSystem {
    /// Una ruta suya para enseñarla: la de un servidor, tal cual; la de este equipo, como en su sistema.
    func shown(_ path: String) -> String {
        self is LocalFileSystem ? LocalFileSystem.shown(path, windows: LocalFileSystem.isWindows) : path
    }
}
