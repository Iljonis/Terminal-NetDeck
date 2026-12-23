import Foundation
import Observation

/// Lo que se hace en la hoja de los espacios de trabajo, igual en las dos apps: elegir, guardar la disposición de la
/// ventana, borrar y abrir. Cada app pinta la hoja y dice en `Host` de dónde sale la disposición y cómo se restaura.
@MainActor @Observable
public final class WorkspaceDraft {
    @MainActor
    public struct Host {
        var load: () throws -> WorkspaceLibrary
        var store: (WorkspaceLibrary) throws -> Void
        /// La disposición de ahora, con ese nombre y ese identificador.
        var capture: (String, UUID) -> Workspace
        /// Lo abre, sustituyendo o no las pestañas de ahora; `false` si no se ha podido o no se ha querido.
        var restore: (Workspace, Bool) async -> Bool
        var ask: EditorAsk
        var finish: () -> Void

        public init(load: @escaping () throws -> WorkspaceLibrary, store: @escaping (WorkspaceLibrary) throws -> Void,
                    capture: @escaping (String, UUID) -> Workspace, restore: @escaping (Workspace, Bool) async -> Bool,
                    ask: EditorAsk, finish: @escaping () -> Void) {
            (self.load, self.store, self.capture) = (load, store, capture)
            (self.restore, self.ask, self.finish) = (restore, ask, finish)
        }
    }

    public private(set) var library = WorkspaceLibrary()
    /// nil: uno nuevo.
    public private(set) var selected: Workspace.ID?
    public var name = ""
    /// Con una pregunta delante o abriendo uno.
    public private(set) var busy = false
    private var message = ""
    /// Por qué no se han podido leer: no se guarda ni se borra nada.
    private var problem: String?

    public init() {}

    public var picked: Workspace? { library.workspaces.first { $0.id == selected } }
    public var canRemove: Bool { picked != nil && problem == nil }
    public func canSave(anyTab: Bool) -> Bool { !name.trimmed.isEmpty && anyTab && problem == nil }
    /// La línea de debajo del nombre: lo último que ha pasado o, si nada, dónde se guardan.
    public var note: String { message.isEmpty ? (problem ?? AppPaths.tilde(WorkspaceLibrary.defaultURL.path)) : message }

    public func load(_ host: Host) {
        (library, selected, name, message, problem) = (WorkspaceLibrary(), nil, "", "", nil)
        do { library = try host.load() } catch { problem = error.localizedDescription }
    }

    /// nil: «Nuevo».
    public func choose(_ id: Workspace.ID?) {
        selected = id
        name = picked?.name ?? ""
    }

    /// Guarda la disposición de ahora: en el elegido (preguntando antes) o en uno nuevo, que queda elegido.
    public func save(_ host: Host) {
        act { [self] in
            let name = name.trimmed
            if selected != nil, !(await host.ask.confirm(L("¿Actualizar este espacio?"),
                                                         L("Se guardará la disposición actual de la ventana."), ok: L("Guardar"))) { return }
            let w = host.capture(name, selected ?? UUID())
            let saved = change(host) { lib in
                if let i = lib.workspaces.firstIndex(where: { $0.id == w.id }) { lib.workspaces[i] = w } else { lib.workspaces.append(w) }
            }
            guard saved else { return }
            choose(w.id)
            message = L("✓ Espacio guardado")
        }
    }

    public func remove(_ host: Host) {
        act { [self] in
            guard let w = picked, await host.ask.confirm(L("¿Borrar el espacio «\(w.name)»?"),
                                                         L("Las sesiones y las pestañas abiertas se conservan."),
                                                         ok: L("Borrar"), destructive: true) else { return }
            if change(host, { $0.workspaces.removeAll { $0.id == w.id } }) { choose(nil) }
        }
    }

    public func open(_ host: Host, replacing: Bool) {
        act { [self] in
            if let w = picked, await host.restore(w, replacing) { host.finish() }
        }
    }

    /// Sobre lo que hay guardado en este momento: otra ventana ha podido cambiarlo.
    private func change(_ host: Host, _ edit: (inout WorkspaceLibrary) -> Void) -> Bool {
        do {
            var lib = try host.load()
            edit(&lib)
            try host.store(lib)
            library = lib
            return true
        } catch {
            message = "✗ " + error.localizedDescription
            return false
        }
    }

    private func act(_ body: @escaping @MainActor () async -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            await body()
            busy = false
        }
    }
}

extension WorkspaceTab {
    /// Una pestaña abierta. El panel SFTP, también el oculto, va explícito: si no, al restaurar lo reabriría el estado global
    /// de esa sesión.
    public init(open id: UUID, route: ConnectionRoute, panel: SFTPPanelLayout?) {
        self.init(id: id, route: route, panel: panel ?? (SFTPPanel.offers(route) ? SFTPPanelLayout(visible: false) : nil))
    }
}

extension Workspace {
    /// Lo que se va a abrir, preguntando por las sesiones que faltan y, si se sustituyen las pestañas, por las conexiones
    /// que se cierran. nil: no se sigue, y `say` ha dicho por qué (si no es que se ha cancelado).
    @MainActor
    public func tabsToOpen(replacing: Bool, anyTab: Bool, sessions: SessionManager, ask: EditorAsk,
                           say: (String) -> Void) async -> [WorkspaceTab]? {
        do {
            let resolved = try resolve(using: sessions)
            guard !resolved.tabs.isEmpty else {
                say(L("✗ El espacio no tiene sesiones disponibles"))
                return nil
            }
            if !resolved.missing.isEmpty,
               !(await ask.confirm(L("Faltan sesiones del espacio"), resolved.missing.joined(separator: ", "),
                                   ok: L("Abrir las disponibles"))) { return nil }
            if replacing, anyTab,
               !(await ask.confirm(L("¿Sustituir las pestañas abiertas?"),
                                   L("Se cerrarán las conexiones actuales. Las copias del editor remoto se conservan."),
                                   ok: L("Sustituir pestañas"), destructive: true)) { return nil }
            return resolved.tabs
        } catch {
            say("✗ " + error.localizedDescription)
            return nil
        }
    }
}
