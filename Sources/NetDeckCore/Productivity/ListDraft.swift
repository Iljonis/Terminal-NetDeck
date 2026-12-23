import Foundation
import Observation

/// Lo que se edita en las listas de equipos, igual en las dos apps: las guardadas, la que hay a la vista y lo que se puede
/// hacer con ellas. Cada app pinta la lista y el formulario, y dice en `Host` dónde se guardan y cómo se abren.
@MainActor @Observable
public final class ListDraft {
    @MainActor
    public struct Host {
        var load: () throws -> ListLibrary
        var store: (ListLibrary) throws -> Void
        var sessions: () -> SessionManager
        var credentials: () -> [CredentialRef]
        var ask: EditorAsk
        /// Cierra la hoja (o los Ajustes) para ver las pestañas.
        var finish: () -> Void
        var run: (JumpList) -> Void

        public init(load: @escaping () throws -> ListLibrary, store: @escaping (ListLibrary) throws -> Void,
                    sessions: @escaping () -> SessionManager, credentials: @escaping () -> [CredentialRef], ask: EditorAsk,
                    finish: @escaping () -> Void, run: @escaping (JumpList) -> Void) {
            (self.load, self.store, self.sessions, self.credentials) = (load, store, sessions, credentials)
            (self.ask, self.finish, self.run) = (ask, finish, run)
        }
    }

    public struct Form: Equatable, Sendable {
        public var name = "", jump = "", user = "", credential = "", devices = ""
    }

    public enum Action { case duplicate, rename, remove }

    public private(set) var library = ListLibrary()
    /// nil: una nueva, sin guardar.
    public private(set) var selected: SavedList.ID?
    public var form = Form()
    public var message = ""
    /// Lo que había al elegir o guardar la lista: si lo de ahora no es igual, hay cambios sin guardar.
    private var saved = Form()
    @ObservationIgnored private let once = OneAtATime()
    /// Ya se ha abierto una y la hoja se está cerrando: un segundo clic no la abre otra vez.
    @ObservationIgnored private var opened = false

    public init() {}

    public var dirty: Bool { form != saved }
    public var hasName: Bool { !form.name.trimmed.isEmpty }
    public var canOpen: Bool { !form.jump.isEmpty && !DeviceListText.parse(form.devices).devices.isEmpty }

    // MARK: lo que se enseña

    /// Las guardadas para el selector de la hoja; la primera, la nueva.
    public var options: FormOptions<SavedList.ID?> {
        [(nil, L("(nueva, sin guardar)"))] + library.lists.map { ($0.id, $0.name) }
    }

    public func jumpOptions(_ sessions: SessionManager) -> FormOptions<String> {
        (form.jump.isEmpty || sessions.profile(named: form.jump) != nil ? [] : [(form.jump, form.jump)])
            + sessions.profiles.map { ($0.name, $0.displayName) }
    }

    /// `known`: las del Llavero (también las de un solo equipo).
    public func credentialOptions(_ known: [CredentialRef]) -> FormOptions<String> {
        [("", L("(a mano)"))]
            + (form.credential.isEmpty || known.contains { $0.account == form.credential } ? []
                : [(form.credential, L("\(form.credential) (no está en el Llavero)"))])
            + known.map { ($0.account, $0.account) }
    }

    public var devicesNote: String {
        L("\(DeviceListText.parse(form.devices).devices.count) equipos · una sola pestaña prueba la contraseña a la vez; si falla, no se escribe en las demás")
    }

    /// Lo escrito que no vale, si lo hay.
    public var rejectedNote: String? {
        let rejected = DeviceListText.parse(form.devices).rejected
        return rejected.isEmpty ? nil : L("No valen (se ignoran): \(rejected.prefix(5).joined(separator: " · "))")
    }

    // MARK: la lista

    public func load(_ host: Host) {
        (library, form, message, opened) = (ListLibrary(), Form(), "", false)
        do { library = try host.load() } catch {
            ErrorLog.error("listas", "no se han podido leer: \(error.localizedDescription)")
            message = "✗ \(error.localizedDescription)"
        }
        if library.lists.isEmpty { form.jump = host.sessions().profiles.first?.name ?? "" }
        let problem = message
        pick(library.lists.first?.id)
        message = problem                           // (que no se pierda el aviso de que no se han podido leer)
    }

    /// Elegir otra lista (o una nueva, `nil`): si la de ahora tiene cambios, antes se pregunta.
    public func choose(_ id: SavedList.ID?, _ host: Host) {
        guard id != selected || id == nil else { return }
        once { [self] in if await leave(host) { pick(id) } }
    }

    /// Con la elegida o, desde el menú de su fila, con otra: antes se deja la de ahora (preguntando si tiene cambios).
    public func perform(_ action: Action, on id: SavedList.ID? = nil, _ host: Host) {
        once { [self] in
            if let id, id != selected {
                guard await leave(host) else { return }
                pick(id)
            }
            guard let id = selected, let list = library.list(id) else { return }
            switch action {
            case .duplicate: await duplicate(id, host)
            case .rename: await rename(list, host)
            case .remove: await remove(list, host)
            }
        }
    }

    private func pick(_ id: SavedList.ID?) {
        selected = id
        if let l = library.list(id) {
            form = Form(name: l.name, jump: l.jump, user: l.user, credential: l.credential, devices: l.devices.joined(separator: "\n"))
        } else {
            (form.name, form.devices) = (library.uniqueName("lista"), "")
        }
        message = ""
        saved = form
    }

    /// Copia de la guardada: si la de ahora tiene cambios, antes se pregunta (para que la copia los lleve o no).
    private func duplicate(_ id: SavedList.ID, _ host: Host) async {
        guard await leave(host), let copy = library.duplicate(id) else { return }
        pick(copy.id)
        store(host, L("✓ Copia «\(copy.name)»"))
    }

    private func rename(_ list: SavedList, _ host: Host) async {
        guard let name = await host.ask.name(L("Renombrar la lista «\(list.name)»"), value: list.name),
              library.rename(list.id, to: name) else { return }
        // (sólo cambia el nombre: lo demás que estuviera sin guardar sigue así, también un nombre cambiado a mano)
        if form.name == list.name {
            form.name = library.list(list.id)?.name ?? name
            saved.name = form.name
        }
        store(host, L("✓ Renombrada"))
    }

    private func remove(_ list: SavedList, _ host: Host) async {
        guard await host.ask.confirm(L("¿Borrar la lista «\(list.name)»?"),
                                     L("Queda una copia en listas.json.anterior. Las contraseñas del Llavero no se tocan."),
                                     ok: L("Borrar"), destructive: true) else { return }
        library.remove(list.id)
        pick(library.lists.first?.id)
        store(host, L("✓ Borrada"))
    }

    // MARK: guardar y abrir

    /// Antes de cambiar de lista, cerrar la hoja o salir de la sección de Ajustes.
    public func leave(_ host: Host) async -> Bool {
        guard dirty else { return true }
        return await host.ask.leave(L("La lista «\(form.name)» tiene cambios sin guardar")) { save(host) }
    }

    /// Guarda la de ahora (nueva o cambiada); `false` si no se ha podido (sin nombre o al escribir el archivo).
    @discardableResult
    public func save(_ host: Host) -> Bool {
        guard hasName else {
            message = L("✗ Ponle un nombre a la lista")
            return false
        }
        let l = library.upsert(current)
        selected = l.id
        // (si no se ha podido escribir, sigue constando como cambiada: al salir se vuelve a preguntar)
        guard store(host, L("✓ Lista «\(l.name)» guardada")) else { return false }
        let ok = message
        pick(l.id)
        message = ok
        return true
    }

    /// Abre la lista tal como está, sin guardarla. En Ajustes (`embedded`) y con cambios sin guardar, los Ajustes siguen
    /// abiertos para no perderlos; si no, se cierran (o la hoja) para ver las pestañas.
    public func open(_ host: Host, embedded: Bool) {
        guard canOpen, !opened else { return }
        let list = current.jumpList(credentials: host.credentials(), sessions: host.sessions())
        if embedded, dirty { message = L("✓ «\(form.name)» abierta sin guardar: los cambios siguen aquí") } else {
            opened = true
            host.finish()
        }
        host.run(list)
    }

    /// Un equipo por línea (o la primera columna de un .csv): se añaden a los que ya hay.
    public func importDevices(from url: URL) {
        do {
            guard let text = try SafeFile.read(url) else { return }
            let r = DeviceListText.parse(DeviceListText.importing(text))
            form.devices = [form.devices.trimmed, r.devices.map(\.description).joined(separator: "\n")]
                .filter { !$0.isEmpty }.joined(separator: "\n")
            message = L("\(r.devices.count) equipos importados de \(url.lastPathComponent)")
                + (r.rejected.isEmpty ? "" : L(" · \(r.rejected.count) no valen (se ignoran)"))
        } catch {
            ErrorLog.error("importar", "\(url.lastPathComponent): \(error.localizedDescription)")
            message = "✗ \(error.localizedDescription)"
        }
    }

    private var current: SavedList {
        SavedList(id: selected ?? UUID(), name: form.name.trimmed, jump: form.jump, user: form.user.trimmed,
                  credential: form.credential, devices: DeviceListText.parse(form.devices).devices.map(\.description))
    }

    @discardableResult
    private func store(_ host: Host, _ ok: String) -> Bool {
        do {
            try host.store(library)
            message = ok
            return true
        } catch {
            ErrorLog.error("listas", "no se han podido guardar: \(error.localizedDescription)")
            message = "✗ \(error.localizedDescription)"
            return false
        }
    }
}

extension SavedList {
    /// La segunda línea de cada lista: cuántos equipos y por qué salto.
    public var summary: String { L("\(devices.count) equipos") + (jump.isEmpty ? "" : "  ⟵ \(jump)") }
}
