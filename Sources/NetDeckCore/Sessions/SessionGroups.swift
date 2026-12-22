import Foundation

/// Gestionar grupos (renombrar, quitar, su contraseña) y exportar sesiones: lo hacen igual el gestor del Mac y la
/// barra lateral de Windows. Con `includingSubfolders`, «Clientes» alcanza también a «Clientes/Madrid».
extension SessionFile {
    private func affects(_ group: String, in target: String, subfolders: Bool) -> Bool {
        group == target || (subfolders && GroupTree.contains(target, group))
    }

    /// Las sesiones del grupo pasan a `new`; la contraseña del grupo se va con él. Un nombre vacío o igual no cambia nada.
    public mutating func renameGroup(_ group: String, to new: String, includingSubfolders: Bool = false) {
        let new = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !new.isEmpty, new != group else { return }
        func renamed(_ g: String) -> String {
            guard g != group else { return new }
            let rest = GroupTree.components(g).dropFirst(GroupTree.components(group).count)
            return ([new] + rest).joined(separator: "/")
        }
        for i in sessions.indices where affects(sessions[i].group, in: group, subfolders: includingSubfolders) {
            sessions[i].group = renamed(sessions[i].group)
        }
        for (g, credential) in groupCredentials where affects(g, in: group, subfolders: includingSubfolders) {
            groupCredentials[g] = nil
            groupCredentials[renamed(g)] = credential
        }
    }

    /// Sus sesiones pasan a «General» y sin contraseña de grupo. Las sesiones no se borran.
    public mutating func removeGroup(_ group: String, includingSubfolders: Bool = false) {
        for i in sessions.indices where affects(sessions[i].group, in: group, subfolders: includingSubfolders) {
            sessions[i].group = "General"
        }
        for g in groupCredentials.keys where affects(g, in: group, subfolders: includingSubfolders) {
            groupCredentials[g] = nil
        }
    }

    /// La contraseña con nombre de todo el grupo; nil o vacía la quita.
    public mutating func setGroupCredential(_ name: String?, for group: String) {
        groupCredentials[group] = (name ?? "").isEmpty ? nil : name
    }
}

extension SessionExport {
    /// El nombre que se propone al guardar: el del grupo si es uno solo, o «sesiones».
    public static func suggestedName(groups: Set<String>?, csv: Bool) -> String {
        let base = groups.flatMap { $0.count == 1 ? $0.first : nil }.map(SessionImporter.validName) ?? "sesiones"
        return base + (csv ? ".csv" : ".json")
    }

    /// Escribe el JSON o el CSV de `list` en `url`, de una vez.
    public static func write(_ list: [EditableSession], csv: Bool, to url: URL) throws {
        if csv {
            try Self.csv(list).write(to: url, atomically: true, encoding: .utf8)
        } else {
            try json(list).write(to: url, options: .atomic)
        }
    }
}
