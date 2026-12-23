import Foundation

/// Lo que se ve de una carpeta en los exploradores SFTP/FTP (el del Mac y el de Windows): qué entradas salen (ocultos y
/// filtro), en qué orden y con qué icono. Sólo decide; cada interfaz lo pinta.
public struct RemoteListing: Sendable, Equatable {
    public enum SortKey: String, Sendable { case name, size, permissions, modified }

    /// El tipo de icono de una fila (cada interfaz pone el suyo: SF Symbols en el Mac, Segoe en Windows).
    public enum Icon: Sendable, Equatable { case folder, folderLink, link, other, text, archive, code, file }

    public var filter = ""
    /// Los «.algo» (ocultos por defecto, como en el Finder y el Explorador).
    public var showHidden = false
    public var sortKey = SortKey.name
    public var ascending = true

    public init(filter: String = "", showHidden: Bool = false, sortKey: SortKey = .name, ascending: Bool = true) {
        self.filter = filter
        self.showHidden = showHidden
        self.sortKey = sortKey
        self.ascending = ascending
    }

    /// Sin los ocultos (si no se piden) y, con filtro, sólo los archivos que lo llevan en el nombre (las carpetas se
    /// quedan: dentro puede haber lo que se busca).
    public func isVisible(_ e: RemoteEntry) -> Bool {
        if !showHidden, e.hidden || e.name.hasPrefix(".") { return false }
        let q = filter.trimmingCharacters(in: .whitespaces)
        return q.isEmpty || e.isDirectory || e.name.localizedCaseInsensitiveContains(q)
    }

    /// Carpetas primero y luego por la columna elegida (el nombre, en orden natural).
    public func sorted(_ list: [RemoteEntry]) -> [RemoteEntry] {
        list.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            let r: Bool = switch sortKey {
            case .name: a.name.localizedStandardCompare(b.name) == .orderedAscending
            case .size: (a.size ?? 0) < (b.size ?? 0)
            case .permissions: (a.permissions ?? 0) < (b.permissions ?? 0)
            case .modified: (a.modified ?? .distantPast) < (b.modified ?? .distantPast)
            }
            return ascending ? r : !r
        }
    }

    /// Las filas de una carpeta (sin árbol): ordenadas y sin lo que no se ve.
    public func rows(_ list: [RemoteEntry]) -> [RemoteEntry] { sorted(list).filter(isVisible) }

    /// Las filas del árbol (entrada y nivel), en orden: debajo de cada carpeta desplegada, lo que ya se ha leído de ella.
    public func tree(_ list: [RemoteEntry], expanded: Set<String>,
                     children: [String: [RemoteEntry]]) -> [(entry: RemoteEntry, depth: Int)] {
        var out: [(entry: RemoteEntry, depth: Int)] = []
        func add(_ list: [RemoteEntry], _ depth: Int) {
            for e in rows(list) {
                out.append((e, depth))
                if e.isDirectory, expanded.contains(e.path), let c = children[e.path] { add(c, depth + 1) }
            }
        }
        add(list, 0)
        return out
    }

    /// Clic en la cabecera: la misma columna da la vuelta al orden; otra empieza de menor a mayor.
    public mutating func sort(by k: SortKey) {
        if sortKey == k { ascending.toggle() } else { sortKey = k; ascending = true }
    }

    /// Un tamaño como lo escribe el Finder: «17 bytes», «524 KB», «3,4 MB».
    public static func size(_ n: Int64) -> String {
        #if os(Windows)
        if n == 0 { return L("Cero KB") }                    // (allí Foundation sólo lo sabe en inglés)
        #endif
        return ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }

    /// Lo que ocupan los archivos de una lista (el pie: «12 elementos · 3,4 MB»).
    public static func bytes(_ list: [RemoteEntry]) -> Int64 {
        list.filter { !$0.isDirectory }.compactMap(\.size).reduce(0, +)
    }

    public static func icon(for e: RemoteEntry) -> Icon {
        switch e.kind {
        case .directory: return .folder
        case .link: return e.linkToDirectory ? .folderLink : .link
        case .other: return .other
        case .file:
            let ext = Self.fileExtension(e.name)
            if ["cfg", "conf", "txt", "log", "ini", "yaml", "yml", "json", "xml"].contains(ext) { return .text }
            if ["bin", "img", "iso", "pkg", "tar", "gz", "tgz", "zip", "bz2", "xz"].contains(ext) { return .archive }
            if ["sh", "py", "pl", "rb", "js"].contains(ext) { return .code }
            return .file
        }
    }

    /// «gz» de «a.tar.gz»; nada en «.bashrc» ni en «LEEME» (como `pathExtension`, sin NSString: corre igual en Windows).
    static func fileExtension(_ name: String) -> String {
        guard let i = name.lastIndex(of: "."), i != name.startIndex else { return "" }
        return String(name[name.index(after: i)...]).lowercased()
    }
}

/// Atrás y adelante de un explorador, como en un navegador.
public struct RemoteHistory: Sendable, Equatable {
    public private(set) var back: [String] = []
    public private(set) var forward: [String] = []

    public init() {}

    /// Se ha abierto `next` estando en `current` (no al ir atrás o adelante): lo de adelante se olvida.
    public mutating func visit(from current: String, to next: String) {
        guard !current.isEmpty, current != next else { return }
        back.append(current)
        forward = []
    }

    /// La carpeta a la que volver (y `current` pasa a «adelante»); nil si no hay.
    public mutating func goBack(from current: String) -> String? {
        guard let p = back.popLast() else { return nil }
        forward.append(current)
        return p
    }

    public mutating func goForward(from current: String) -> String? {
        guard let p = forward.popLast() else { return nil }
        back.append(current)
        return p
    }
}
