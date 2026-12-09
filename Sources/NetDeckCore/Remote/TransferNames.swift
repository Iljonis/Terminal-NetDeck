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

/// Nombres al copiar: cuáles chocan con lo del destino y cuáles quedan con cada elección (`TransferRun.bridge`).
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

    /// El nombre en el destino de cada raíz que sí se copia (las de nombre nil en `names`, fuera).
    static func roots(_ names: [String], _ plan: [String: String?]) -> [String: String] {
        var out: [String: String] = [:]
        for n in names {
            let target: String? = plan[n] ?? n
            if let target { out[n] = target }
        }
        return out
    }

    /// «informe/a.txt» con la raíz «informe» copiada como «informe 2» → «informe 2/a.txt».
    static func renamed(_ relative: String, _ roots: [String: String]) -> String {
        let first = relative.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard let root = first.first.map(String.init), let to = roots[root], to != root else { return relative }
        return first.count > 1 ? to + "/" + first[1] : to
    }
}
