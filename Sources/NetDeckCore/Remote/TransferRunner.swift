import Foundation

/// Qué hacer con lo que ya existe en el destino al copiar (un solo aviso por copia, el mismo en Mac y Windows).
public enum ConflictChoice: Sendable, Equatable {
    /// Sustituir (los archivos se reemplazan sin dejar medio archivo; en una carpeta que ya existe, se copia dentro).
    case replace
    /// Copiar con otro nombre: «informe 2.txt», «carpeta 2».
    case keepBoth
    /// Dejar lo que hay y no copiar esos.
    case skip
}

/// Nombres al copiar: cuáles chocan con lo del destino y cuáles quedan con cada elección.
public enum TransferNames {
    /// Los de `names` que ya están en `existing` (sin mirar mayúsculas si el destino no las distingue: el Mac y
    /// Windows).
    public static func clashes(_ names: [String], existing: [String], caseInsensitive: Bool) -> [String] {
        let key: (String) -> String = { caseInsensitive ? $0.lowercased() : $0 }
        let there = Set(existing.map(key))
        return names.filter { there.contains(key($0)) }
    }

    /// «informe.txt» → «informe 2.txt», «informe 3.txt»…; «carpeta» → «carpeta 2»; «.bashrc» → «.bashrc 2».
    public static func free(_ name: String, taken: (String) -> Bool) -> String {
        guard taken(name) else { return name }
        let ext = RemoteListing.fileExtension(name)
        let base = ext.isEmpty ? name : String(name.dropLast(ext.count + 1))
        for i in 2...999 {
            let candidate = ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)"
            if !taken(candidate) { return candidate }
        }
        let tag = UUID().uuidString.prefix(6).lowercased()
        return ext.isEmpty ? "\(base) \(tag)" : "\(base) \(tag).\(ext)"
    }

    /// Con qué nombre se copia cada uno de `names` en una carpeta con `existing` (nil: se salta). Con «mantener los
    /// dos», los nombres nuevos tampoco chocan entre sí.
    public static func plan(_ names: [String], existing: [String], choice: ConflictChoice,
                            caseInsensitive: Bool) -> [String: String?] {
        let key: (String) -> String = { caseInsensitive ? $0.lowercased() : $0 }
        var taken = Set(existing.map(key))
        var out: [String: String?] = [:]
        for n in names {
            guard taken.contains(key(n)) else { out[n] = n; taken.insert(key(n)); continue }
            switch choice {
            case .replace: out[n] = n
            case .skip: out[n] = .some(nil)
            case .keepBoth:
                let fresh = free(n) { taken.contains(key($0)) }
                taken.insert(key(fresh))
                out[n] = fresh
            }
        }
        return out
    }
}

/// Avisos de una copia en marcha (para la barra de progreso de cada app).
public struct TransferEvents: Sendable {
    /// Lo que suman los archivos (al acabar de recorrer las carpetas).
    public var total: @Sendable (Int64) async -> Void
    /// Bytes copiados hasta ahora, de toda la copia (cada `Transfer.progressInterval`).
    public var progress: @Sendable (Int64) -> Void
    /// Un archivo más (con los bytes copiados hasta ahora y si su MD5 se ha comprobado en el destino).
    public var fileDone: @Sendable (_ copied: Int64, _ verified: Bool) async -> Void

    public init(total: @escaping @Sendable (Int64) async -> Void = { _ in },
                progress: @escaping @Sendable (Int64) -> Void = { _ in },
                fileDone: @escaping @Sendable (Int64, Bool) async -> Void = { _, _ in }) {
        self.total = total
        self.progress = progress
        self.fileDone = fileDone
    }
}

/// Copiar entre dos `RemoteFileSystem` (servidor ↔ servidor, este equipo ↔ servidor): lectura y escritura a la vez,
/// sin medio archivo en el destino y sin tocar nunca el origen (`SourceGuard`). Lo usan el Mac y Windows.
public enum TransferRunner {
    /// Copia `entries` de `src` a la carpeta `dir` de `dst`. `names`: con qué nombre va cada raíz (el de
    /// `TransferNames.plan`; nil o sin entrada = el suyo). Las de nombre nil en `names` no se copian.
    public static func copy(_ entries: [RemoteEntry], from src: any RemoteFileSystem, to dst: any RemoteFileSystem,
                            dir: String, names: [String: String?] = [:], verify: Bool,
                            events: TransferEvents = TransferEvents()) async throws {
        var roots: [String: String] = [:]
        var todo: [RemoteEntry] = []
        for e in entries {
            let target: String? = names[e.name] ?? e.name
            guard let target else { continue }
            roots[e.name] = target
            todo.append(e)
        }
        let items = try await plan(todo, in: src)
        await events.total(items.compactMap(\.size).reduce(0, +))
        let origin = SourceGuard.remote(src, to: dst)                          // (el origen, de sólo lectura)
        var copied: Int64 = 0
        for it in items {
            try Task.checkCancellation()
            let relative = renamed(it.relative, roots)
            guard RemoteOps.isSafeRelative(relative) else { continue }        // (nombres del origen que saldrían de `dir`)
            let target = RemotePath.join(dir, relative)
            if it.isDirectory {
                try? await dst.makeDirectory(target)                           // (si ya existe, se sigue)
                continue
            }
            try await origin.check(source: it.source, target: target)
            let base = copied
            let reader = try await src.openRead(it.source)
            let writer: AtomicRemoteWriter
            do { writer = try await AtomicRemoteWriter.open(dst, target, verify: verify) } catch {
                await reader.close()
                throw error
            }
            try await Transfer.copy(from: reader, to: writer) { n in events.progress(base + n) }
            copied = base + (it.size ?? 0)
            await events.fileDone(copied, verify)
        }
    }

    /// «informe/a.txt» con la raíz «informe» copiada como «informe 2» → «informe 2/a.txt».
    static func renamed(_ relative: String, _ roots: [String: String]) -> String {
        let first = relative.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard let root = first.first.map(String.init), let to = roots[root], to != root else { return relative }
        return first.count > 1 ? to + "/" + first[1] : to
    }

    /// Todo lo que cuelga de `entries` (con el tamaño de los archivos sueltos que el listado no daba).
    public static func plan(_ entries: [RemoteEntry], in fs: any RemoteFileSystem) async throws -> [TransferItem] {
        var out: [TransferItem] = []
        for e in entries {
            var items = try await RemoteOps.plan(fs, e)
            if !e.isDirectory, items.first?.size == nil, let n = await fs.size(of: e.path) { items[0].size = n }
            out += items
        }
        return out
    }
}
