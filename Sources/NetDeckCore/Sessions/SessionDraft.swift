import Foundation
import Observation

/// Lo que se edita en el gestor de sesiones, igual en las dos apps: el archivo sin guardar, la sesión elegida y lo que se
/// puede hacer con ellos. Cada app pinta la lista y el formulario, y dice en `Host` cómo se guarda y cómo se conecta.
@MainActor @Observable
public final class SessionDraft {
    /// Con qué se abre el gestor.
    public enum Focus: Equatable, Sendable {
        case session(String)
        case new(group: String?, kind: SessionProfile.Transport = .ssh)
        case duplicate(String)
        case importing
    }

    public struct Host {
        /// Guarda el archivo; el motivo, si no se ha podido.
        var store: @MainActor (SessionFile) async -> String?
        var sessions: @MainActor () -> SessionManager
        var open: @MainActor (SessionProfile) -> Void
        var openUnsaved: @MainActor (ConnectionRoute) -> Void
        /// Con la pestaña ya abierta: cierra el gestor (o los Ajustes) para verla.
        var finish: @MainActor () -> Void

        public init(store: @escaping @MainActor (SessionFile) async -> String?,
                    sessions: @escaping @MainActor () -> SessionManager,
                    open: @escaping @MainActor (SessionProfile) -> Void,
                    openUnsaved: @escaping @MainActor (ConnectionRoute) -> Void,
                    finish: @escaping @MainActor () -> Void) {
            (self.store, self.sessions, self.open, self.openUnsaved, self.finish) = (store, sessions, open, openUnsaved, finish)
        }
    }

    public var file = SessionFile()
    public private(set) var saved = SessionFile()
    public var selected: UUID?
    /// A la derecha, la importación en vez del formulario.
    public var importing = false
    public var message = ""
    /// Mientras se guardan: ni cerrar, ni conectar, ni volver a guardar.
    public let gate = EditorSaveGate()

    public init() {}

    public var index: Int? { file.sessions.firstIndex { $0.id == selected } }
    public var session: EditableSession? { index.map { file.sessions[$0] } }
    public var dirty: Bool { file.render() != saved.render() }

    public func load(_ file: SessionFile, focus: Focus? = nil) {
        (self.file, saved, selected, importing, message) = (file, file, nil, false, "")
        switch focus {
        case .session(let name): selected = file.sessions.first { $0.name == name }?.id
        case .new(let group, let kind): add(to: group, kind: kind)
        case .duplicate(let name):
            selected = file.sessions.first { $0.name == name }?.id
            duplicate()
        case .importing: importing = true
        case nil: selected = file.sessions.first?.id
        }
    }

    // MARK: la lista

    public func matching(_ query: String, in group: String) -> [EditableSession] {
        let q = query.trimmed.lowercased()
        return file.sessions.filter { s in
            s.group == group && (q.isEmpty || [s.name, s.label, s.host, s.user, s.summary, s.group, s.kind.label, s.serial.device]
                .contains { $0.lowercased().contains(q) })
        }
    }

    public func choose(_ id: UUID) {
        importing = false
        selected = id
    }

    /// Una nueva, la última de su grupo (sin decirlo, el primero).
    public func add(to group: String?, kind: SessionProfile.Transport = .ssh) {
        let g = group ?? file.groups.first ?? "General"
        let s = EditableSession.new(group: g, name: file.uniqueName("nueva"), kind: kind)
        file.sessions.insert(s, at: (file.sessions.lastIndex { $0.group == g }).map { $0 + 1 } ?? file.sessions.count)
        choose(s.id)
    }

    public func duplicate() {
        guard let i = index else { return }
        let copy = file.sessions[i].copy(named: file.uniqueName("\(file.sessions[i].name)-2"))
        file.sessions.insert(copy, at: i + 1)
        choose(copy.id)
    }

    /// Un puesto arriba o abajo dentro de su grupo.
    public func move(_ step: Int) {
        if let selected { file.move(selected, by: step) }
    }

    /// Arrastrada sobre otra: se pone delante, en su grupo (el orden es el del archivo).
    public func drop(_ id: UUID, onto other: UUID) {
        guard id != other else { return }
        file.move(id, to: other)
        selected = id
    }

    /// Por su id: mientras se preguntaba, la lista pudo cambiar.
    public func remove(_ id: UUID) {
        guard let at = file.sessions.firstIndex(where: { $0.id == id }) else { return }
        file.sessions.remove(at: at)
        selected = file.sessions.indices.contains(at) ? file.sessions[at].id : file.sessions.last?.id
    }

    // MARK: el formulario

    /// Una ya guardada conserva su alias: renombrarla sólo cambia lo que se ve.
    public func rename(_ typed: String) {
        guard let i = index else { return }
        file.setDisplayName(typed, at: i, keepAlias: saved.sessions.contains { $0.id == selected })
    }

    /// Al elegir una contraseña en un equipo sin usuario, se escribe el habitual de esa contraseña (a la vista).
    public func use(_ credential: String, users: CredentialUsers) {
        guard let i = index else { return }
        file.sessions[i].credential = credential
        if let user = users.prefill(for: credential, current: file.sessions[i].user) { file.sessions[i].user = user }
    }

    // MARK: importar y exportar

    /// Lo que se puede importar de un archivo o carpeta; lo descartado queda en el registro de errores.
    public func read(_ url: URL) -> SessionImporter.Result {
        let r = SessionImporter.read(url, existing: file.sessions)
        if r.sessions.isEmpty { ErrorLog.warning("importar", "\(url.lastPathComponent) (\(r.format)): ninguna sesión que importar") }
        if !r.skipped.isEmpty {
            ErrorLog.warning("importar", "\(url.lastPathComponent): \(r.skipped.count) descartadas: "
                             + r.skipped.prefix(5).map { "\($0.0) (\($0.1))" }.joined(separator: ", "))
        }
        return r
    }

    public func take(_ imported: [EditableSession]) {
        file.sessions += imported
        importing = false
        selected = imported.first?.id
        message = L("\(imported.count) importadas: revísalas y pulsa «Guardar»")
    }

    /// JSON (todos los campos) o CSV (las columnas del importador) de todas o de unos grupos. Nunca contraseñas.
    /// `pick`: el diálogo de guardar de cada sistema, con el nombre propuesto.
    public func export(groups: Set<String>?, csv: Bool, pick: (String) -> URL?) {
        let list = SessionExport.select(file.sessions, groups: groups)
        guard !list.isEmpty else { message = L("✗ No hay sesiones que exportar"); return }
        guard let url = pick(SessionExport.suggestedName(groups: groups, csv: csv)) else { return }
        do {
            try SessionExport.write(list, csv: csv, to: url)
            message = L("✓ \(list.count) exportadas a \(url.lastPathComponent) (sin contraseñas)")
        } catch {
            ErrorLog.error("exportar", "\(url.lastPathComponent): \(error.localizedDescription)")
            message = "✗ \(error.localizedDescription)"
        }
    }

    // MARK: guardar y conectar

    /// «Guardar» o, con `connect`, «Guardar y conectar»: abre la guardada y cierra el gestor si no queda nada sin guardar.
    public func save(connect: Bool, _ host: Host) async {
        let name = session?.name                                // (la de ahora: mientras se guarda puedes elegir otra)
        guard await store(host), connect, let name else { return }
        if let why = gate.blocks(.connect) { message = why; return }
        guard let p = host.sessions().profile(named: name) else {
            message = L("✗ No se encuentra «\(name)» en las sesiones guardadas")
            return
        }
        host.open(p)
        if dirty { message = L("✓ «\(name)» abierta: los cambios sin guardar siguen aquí") } else { finish(host) }
    }

    /// «Conectar»: la sesión tal como está, sin guardarla. Si no ha cambiado, como siempre (con su alias del
    /// ssh_config); si es nueva o ha cambiado, con equipo, usuario, puerto y saltos explícitos. Con cambios sin
    /// guardar el gestor sigue abierto para no perderlos.
    public func connect(_ host: Host) {
        if let why = gate.blocks(.connect) { message = why; return }
        guard let s = session else { return }
        if saved.sessions.contains(where: { $0.id == s.id && $0 == s }), let p = host.sessions().profile(named: s.name) {
            host.open(p)
        } else {
            do { host.openUnsaved(try host.sessions().route(unsaved: s)) } catch {
                message = "✗ \(error.localizedDescription)"
                return
            }
        }
        if dirty { message = L("✓ «\(s.name)» abierta sin guardar: los cambios siguen aquí") } else { finish(host) }
    }

    /// Antes de cerrar el gestor o de salir de su sección de Ajustes. `ask`: 0 guardar, 1 descartar, otro quedarse.
    public func leave(_ host: Host, ask: () async -> Int) async -> Bool {
        if let why = gate.blocks(.close) { message = why; return false }
        guard dirty else { return true }
        switch await ask() {
        case 0: return await store(host) && !dirty               // (cambiado mientras se guardaba: no se cierra)
        case 1: return true
        default: return false
        }
    }

    /// false: no se ha podido (el motivo, en el mensaje).
    private func store(_ host: Host) async -> Bool {
        if let why = gate.blocks(.save) { message = why; return false }
        guard dirty else { return true }
        guard gate.begin() else { return false }
        keepAssigned(host.sessions())
        let toSave = file
        message = L("Guardando…")
        let error = await host.store(toSave)
        gate.end()
        if let error {
            message = "✗ \(error)"
            return false
        }
        saved = toSave
        // (lo que se haya cambiado mientras se guardaba sigue aquí, sin guardar)
        message = dirty ? L("✓ Guardadas; los cambios de mientras se guardaba siguen sin guardar") : L("✓ Guardadas")
        return true
    }

    /// Con el gestor abierto, el askpass, que es otro proceso, puede haberle dado a una sesión su propia contraseña
    /// (`SharedPassword.give`): la que aquí no se ha tocado se queda con la que tenga ahora el archivo.
    private func keepAssigned(_ sessions: SessionManager) {
        // (sin `source` no hay archivo detrás: la demo)
        guard sessions.source != nil, let now = try? SessionFile(contentsOf: sessions.ownFile) else { return }
        for (i, old) in saved.sessions.enumerated() {
            guard let new = now.sessions.first(where: { $0.name == old.name })?.credential, new != old.credential,
                  let j = file.sessions.firstIndex(where: { $0.id == old.id && $0.credential == old.credential }) else { continue }
            (saved.sessions[i].credential, file.sessions[j].credential) = (new, new)
        }
    }

    private func finish(_ host: Host) {
        if let why = gate.blocks(.finish) { message = why } else { host.finish() }
    }
}

extension EditableSession {
    /// La segunda línea de cada sesión en el gestor. `here`: cómo se llama a este equipo en cada sistema.
    public func endpoint(here: String) -> String {
        switch kind {
        case .serial: "\(serial.device) · \(serial.speed) \(serial.frame)"
        case .local: here
        case .ssh, .telnet, .sftp, .ftp:
            (user.isEmpty ? "" : "\(user)@") + (host.isEmpty ? name : host) + (port == "22" || port.isEmpty ? "" : ":\(port)")
                + (jump.isEmpty ? "" : "  ⟵ \(jump)") + (kind == .ssh ? "" : " · \(kind.label)")
        }
    }

    /// Lo mismo en la lista de lo que se va a importar, con el puerto siempre.
    public var importedEndpoint: String {
        (user.isEmpty ? "" : "\(user)@") + "\(host):\(port)" + (jump.isEmpty ? "" : " ⟵ \(jump)") + (kind == .ssh ? "" : " · \(kind.label)")
    }
}
