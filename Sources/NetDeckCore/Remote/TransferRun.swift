import Foundation

// MARK: - estado de una copia

/// Cómo va una copia (la fila de «TRANSFERENCIAS» de los exploradores del Mac y de Windows).
public enum TransferState: Equatable, Sendable {
    case queued, running, done, failed(String), cancelled

    public var finished: Bool {
        switch self {
        case .queued, .running: false
        case .done, .failed, .cancelled: true
        }
    }

    public var failure: String? { if case .failed(let m) = self { m } else { nil } }
}

/// Lo que se enseña de una copia: estado, bytes, archivos y velocidad. Sólo cuenta y escribe; cada interfaz lo guarda
/// en su trabajo (`TransferJob` en el Mac, `TrabajoTransferencia` en Windows) y lo pinta.
public struct TransferStatus: Equatable, Sendable {
    public var state = TransferState.queued
    public var done: Int64 = 0
    public var total: Int64?
    public var files = 0
    /// Archivos cuyo MD5 se ha comprobado en el destino.
    public var verified = 0
    public var started = Date()

    public init() {}

    public var finished: Bool { state.finished }
    public var fraction: Double? { total.map { $0 > 0 ? min(1, Double(done) / Double($0)) : 1 } }
    /// Lo que se llena de la barra (acabada sin saber el total: entera).
    public var bar: Double { fraction ?? (finished ? 1 : 0) }

    /// Bytes por segundo (para «12,3 MB/s»; nada en el primer medio segundo).
    public func speed(now: Date = Date()) -> Double {
        let s = now.timeIntervalSince(started)
        return s > 0.5 ? Double(done) / s : 0
    }

    /// Un archivo más copiado; `upTo`: lo copiado contándolo entero (no retrocede si llega tarde un aviso anterior).
    public mutating func finishedFile(upTo bytes: Int64, verified: Bool) {
        files += 1
        if verified { self.verified += 1 }
        done = max(done, bytes)
    }

    /// El texto de la derecha de la fila: «en cola», «1,2 MB / 3 MB · 800 KB/s», «✓ … archivos · MD5 ✓», «✗ motivo»,
    /// «cancelada». `bytes`: cómo cuenta los bytes cada interfaz.
    public func detail(now: Date = Date(), bytes: (Int64) -> String) -> String {
        let copied = bytes(done)
        switch state {
        case .queued: return L("en cola")
        case .running:
            let v = speed(now: now)
            return copied + (total.map { " / " + bytes($0) } ?? "") + (v > 0 ? " · " + bytes(Int64(v)) + "/s" : "")
        case .done: return L("✓ \(copied) · \(files) archivos") + (verified > 0 ? L(" · MD5 ✓") : "")
        case .failed(let m): return "✗ " + m
        case .cancelled: return L("cancelada")
        }
    }
}

/// La lista de copias de una app (la más nueva, la primera).
public enum TransferQueue {
    /// Como mucho se guardan estas (las acabadas más antiguas se van).
    public static let limit = 30

    /// Quita de `jobs` las acabadas más antiguas hasta dejar `limit` (las que siguen en marcha no se quitan nunca).
    public static func trim<T>(_ jobs: inout [T], limit: Int = limit, finished: (T) -> Bool) {
        var extra = jobs.count - limit
        for i in jobs.indices.reversed() where extra > 0 && finished(jobs[i]) {
            jobs.remove(at: i)
            extra -= 1
        }
    }
}

// MARK: - copiar

/// Lo que cuenta una copia mientras avanza. Llega desde la tarea de la copia (fuera del hilo de la interfaz): cada
/// interfaz lo lleva al suyo (el Mac con `MainActor`, Windows con su `DispatcherQueue`).
public struct TransferReport: Sendable {
    /// Los bytes de todos los archivos (en cuanto se sabe, antes de copiar nada).
    public var planned: @Sendable (Int64) async -> Void
    /// Llevamos tantos bytes (pueden llegar desordenados: quedarse con el mayor).
    public var copied: @Sendable (Int64) -> Void
    /// Un archivo más acabado: lo copiado contándolo entero y si se ha comprobado su MD5.
    public var fileDone: @Sendable (_ upTo: Int64, _ verified: Bool) async -> Void
    /// Entre archivo y archivo de una copia a un servidor (para que se vea lo copiado mientras dura).
    public var between: @Sendable () async -> Void

    public init(planned: @escaping @Sendable (Int64) async -> Void = { _ in },
                copied: @escaping @Sendable (Int64) -> Void = { _ in },
                fileDone: @escaping @Sendable (_ upTo: Int64, _ verified: Bool) async -> Void = { _, _ in },
                between: @escaping @Sendable () async -> Void = {}) {
        self.planned = planned
        self.copied = copied
        self.fileDone = fileDone
        self.between = between
    }
}

/// Las copias de los exploradores (las mismas en el Mac y en Windows): de un servidor a otro en memoria, del servidor
/// a una carpeta local y de lo local a un servidor, archivos o carpetas enteras. Sólo copian y cuentan; quién las
/// lanza, las cancela y las pinta es cosa de cada interfaz. `@concurrent`: fuera del actor de quien llama (los planes,
/// las lecturas locales y el MD5 no van por el hilo principal).
public enum TransferRun {
    /// Entre dos servidores (o el mismo, o el panel local y un servidor con `LocalFileSystem`): lectura y escritura a la
    /// vez, en memoria; nada pasa por el disco local. `names`: con qué nombre va cada uno de `entries` en `dir` (el de
    /// `TransferNames.plan`: «nombre 2» o nil, que no se copia); sin entrada, el suyo.
    @concurrent public static func bridge(_ entries: [RemoteEntry], from src: any RemoteFileSystem, to dst: any RemoteFileSystem,
                                          dir: String, names: [String: String?] = [:], verify: Bool,
                                          report: TransferReport) async throws {
        let roots = TransferNames.roots(entries.map(\.name), names)
        let items = try await plan(entries.filter { roots[$0.name] != nil }, in: src)
        await report.planned(items.compactMap(\.size).reduce(0, +))
        let origin = SourceGuard.remote(src, to: dst)                           // (el origen, de sólo lectura)
        let tally = Tally()
        for it in items {
            try Task.checkCancellation()
            let relative = TransferNames.renamed(it.relative, roots)
            guard RemoteOps.isSafeRelative(relative) else { continue }         // (nombres del origen que saldrían de `dir`)
            // (y los que sólo aquí serían otra carpeta: en el panel local de Windows, «..\x», «C:» o «dir.»)
            if let name = relative.split(separator: "/").map(String.init).first(where: { !dst.isValidName($0) }) {
                throw RemoteError(L("Nombre no válido: «\(name)»"))
            }
            let target = RemotePath.join(dir, relative)
            if it.isDirectory {
                try? await dst.makeDirectory(target)                           // (si ya existe, se sigue)
                continue
            }
            try await origin.check(source: it.source, target: target)
            try await copy(it, tally: tally, verify: verify, report: report,
                           from: { try await src.openRead(it.source) },
                           to: { try await AtomicRemoteWriter.open(dst, target, verify: verify) })
            await report.between()
        }
    }

    /// Del servidor a una carpeta local, sin pisar nada (`freeName`: «nombre 2.ext» si ya existe). `localName`: el
    /// nombre local de cada trozo de la ruta (nil: ese elemento no se baja); en el Mac, el del servidor si es válido; en
    /// Windows, además, sin los caracteres que no admite.
    @concurrent public static func download(_ entries: [RemoteEntry], from src: any RemoteFileSystem, to folder: URL,
                                            verify: Bool,
                                            localName: @escaping @Sendable (String) -> String? = { RemotePath.isValidName($0) ? $0 : nil },
                                            freeName: @escaping @Sendable (URL) -> URL = TransferRun.freeName,
                                            report: TransferReport) async throws {
        let items = try await plan(entries, in: src)
        await report.planned(items.compactMap(\.size).reduce(0, +))
        var roots: [String: URL] = [:]                                         // (raíz pedida → nombre libre en local)
        let tally = Tally()
        for it in items {
            try Task.checkCancellation()
            let raw = it.relative.split(separator: "/").map(String.init)
            let parts = raw.compactMap { RemotePath.isValidName($0) ? localName($0) : nil }
            guard let first = parts.first, parts.count == raw.count else { continue }
            let root = roots[first] ?? freeName(folder.appendingPathComponent(first))
            roots[first] = root
            let url = parts.dropFirst().reduce(root) { $0.appendingPathComponent($1) }
            if it.isDirectory {
                try makeLocalDirectory(url)
                continue
            }
            try await copy(it, tally: tally, verify: verify, report: report,
                           from: { try await src.openRead(it.source) },
                           to: { try LocalFileWriter(url: url, verify: verify) })
        }
    }

    /// De lo local al servidor (archivos o carpetas enteras).
    @concurrent public static func upload(_ urls: [URL], to dst: any RemoteFileSystem, dir: String, verify: Bool,
                                          report: TransferReport) async throws {
        let items = try localPlan(urls)
        await report.planned(items.compactMap(\.size).reduce(0, +))
        let origin = SourceGuard.local(to: dst)                                 // (SFTP al propio equipo: misma carpeta)
        let tally = Tally()
        for it in items {
            try Task.checkCancellation()
            guard RemoteOps.isSafeRelative(it.relative) else { continue }
            let target = RemotePath.join(dir, it.relative)
            if it.isDirectory { try? await dst.makeDirectory(target); continue }
            try await origin.check(source: it.source, target: target)
            try await copy(it, tally: tally, verify: verify, report: report,
                           from: { try LocalFileReader(url: URL(fileURLWithPath: it.source)) },
                           to: { try await AtomicRemoteWriter.open(dst, target, verify: verify) })
            await report.between()
        }
    }

    /// Lo copiado de los archivos ya acabados y lo más alto avisado del que va (el progreso llega desde la tarea que
    /// escribe, no desde la del bucle).
    private final class Tally: @unchecked Sendable {
        private let lock = NSLock()
        private var base: Int64 = 0
        private var seen: Int64 = 0

        var current: Int64 { lock.withLock { base } }

        /// `n` bytes del archivo en curso: devuelve el total que se enseña.
        func progress(_ n: Int64, from start: Int64) -> Int64 {
            lock.withLock {
                seen = max(seen, start + n)
                return start + n
            }
        }

        /// Acabado uno de `size` bytes (si se sabe): lo copiado hasta ahora.
        func finish(from start: Int64, size: Int64?) -> Int64 {
            lock.withLock {
                base = max(seen, start + (size ?? 0))
                return base
            }
        }
    }

    /// Un archivo: abre origen y destino (si el destino no se abre, el origen se cierra: sin conexiones colgadas), copia
    /// y cuenta.
    private static func copy(_ it: TransferItem, tally: Tally, verify: Bool, report: TransferReport,
                             from open: @Sendable () async throws -> any RemoteReader,
                             to create: @Sendable () async throws -> any RemoteWriter) async throws {
        let start = tally.current
        let reader = try await open()
        let writer: any RemoteWriter
        do { writer = try await create() } catch {
            await reader.close()
            throw error
        }
        let copied = report.copied
        try await Transfer.copy(from: reader, to: writer) { n in copied(tally.progress(n, from: start)) }
        await report.fileDone(tally.finish(from: start, size: it.size), verify)
    }

    /// Lo que hay que copiar de unas entradas del servidor (el tamaño de un archivo suelto que el listado no trae, por
    /// SIZE).
    public static func plan(_ entries: [RemoteEntry], in fs: any RemoteFileSystem) async throws -> [TransferItem] {
        var out: [TransferItem] = []
        for e in entries {
            var items = try await RemoteOps.plan(fs, e)
            if !e.isDirectory, items.first?.size == nil, let n = await fs.size(of: e.path) { items[0].size = n }
            out += items
        }
        return out
    }

    /// Lo que cuelga de unas rutas locales (sin seguir enlaces). Rutas relativas con «/».
    public static func localPlan(_ urls: [URL]) throws -> [TransferItem] {
        var out: [TransferItem] = []
        let fm = FileManager.default
        for u in urls {
            let name = u.lastPathComponent
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: u.path, isDirectory: &isDir) else { continue }
            if !isDir.boolValue {
                let size = (try? fm.attributesOfItem(atPath: u.path)[.size] as? NSNumber)?.int64Value
                out.append(TransferItem(source: u.path, relative: name, isDirectory: false, size: size))
                continue
            }
            out.append(TransferItem(source: u.path, relative: name, isDirectory: true))
            guard let walk = fm.enumerator(at: u, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey]) else { continue }
            for case let f as URL in walk {
                let v = try? f.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey])
                if v?.isSymbolicLink == true { continue }
                // (por niveles y no quitando el principio de la ruta: el recorrido puede dar otra forma de la misma
                //  carpeta —/var y /private/var en el Mac, letras de unidad en Windows— y saldrían rutas inventadas)
                let rel = ([name] + f.pathComponents.suffix(walk.level)).joined(separator: "/")
                out.append(TransferItem(source: f.path, relative: rel, isDirectory: v?.isDirectory == true,
                                        size: v?.fileSize.map(Int64.init)))
                if out.count > RemoteOps.maxItems { throw RemoteError(L("Más de \(RemoteOps.maxItems) archivos: cópialos por partes")) }
            }
        }
        return out
    }

    /// «informe.txt» → «informe 2.txt» si ya existe en local.
    public static func freeName(_ url: URL) -> URL {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return url }
        let ext = url.pathExtension, base = url.deletingPathExtension().lastPathComponent
        let dir = url.deletingLastPathComponent()
        for i in 2...999 {
            let u = dir.appendingPathComponent(ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)")
            if !fm.fileExists(atPath: u.path) { return u }
        }
        return dir.appendingPathComponent("\(base) \(UUID().uuidString.prefix(6))" + (ext.isEmpty ? "" : ".\(ext)"))
    }

    /// Una carpeta bajada: sólo para el usuario (en Windows, con los permisos de la carpeta de destino).
    private static func makeLocalDirectory(_ url: URL) throws {
        #if os(Windows)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        #else
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        #endif
    }
}

// MARK: - elegir filas

/// Lo elegido en un explorador (las mismas reglas en el Mac y en Windows): clic, Ctrl/⌘ suma o quita, Mayús elige
/// desde la última pulsada hasta ésta.
public struct RemoteSelection: Equatable, Sendable {
    public private(set) var paths: Set<String> = []
    /// La última fila pulsada sin Mayús: de ahí sale el rango.
    public private(set) var anchor: String?

    public init(_ paths: Set<String> = [], anchor: String? = nil) {
        self.paths = paths
        self.anchor = anchor ?? paths.first
    }

    public var isEmpty: Bool { paths.isEmpty }
    public var count: Int { paths.count }
    public func contains(_ path: String) -> Bool { paths.contains(path) }

    /// Un clic en `path`; `rows`: las rutas de las filas que se ven, en orden.
    public mutating func click(_ path: String, rows: [String], adding: Bool, extending: Bool) {
        if adding {
            if paths.contains(path) { paths.remove(path) } else { paths.insert(path) }
        } else if extending, let anchor, let a = rows.firstIndex(of: anchor), let b = rows.firstIndex(of: path) {
            paths = Set(rows[min(a, b)...max(a, b)])
            return                                                             // (el rango sale siempre del mismo sitio)
        } else {
            paths = [path]
        }
        anchor = path
    }

    /// Sólo lo que sigue ahí (tras releer la carpeta).
    public mutating func keep(_ present: Set<String>) {
        paths.formIntersection(present)
        if let a = anchor, !present.contains(a) { anchor = paths.first }
    }

    public mutating func clear() {
        paths = []
        anchor = nil
    }

    /// Las entradas elegidas, en el orden de `rows`.
    public func entries(in rows: [RemoteEntry]) -> [RemoteEntry] { rows.filter { paths.contains($0.path) } }
}
