import Foundation
@testable import NetDeckCore
import Testing

/// Los espacios de trabajo de las dos apps, sin su ventana.
@MainActor @Suite struct WorkspaceDraftTests {
    @MainActor final class App {
        var stored: WorkspaceLibrary
        var failure: Error?
        var answers = Answers()
        var restored: [(name: String, replacing: Bool)] = []
        var finished = 0

        init(_ spaces: [Workspace] = []) { stored = WorkspaceLibrary(workspaces: spaces) }

        var host: WorkspaceDraft.Host {
            .init(load: {
                if let failure = self.failure { throw failure }
                return self.stored
            }, store: { lib in
                if let p = lib.problem { throw WorkspaceError(p) }
                self.stored = lib
            }, capture: { Workspace(id: $1, name: $0, tabs: [tab("core-01")]) },
            restore: { self.restored.append(($0.name, $1)); return true }, ask: answers.ask, finish: { self.finished += 1 })
        }
    }

    private static func tab(_ name: String, session: Bool = false) -> WorkspaceTab {
        var route = ConnectionRoute(title: name, target: Endpoint(user: "tu.usuario", host: "192.0.2.10"))
        if session { route.sessionName = name }
        return WorkspaceTab(route: route)
    }

    private func open(_ names: String...) -> (WorkspaceDraft, App) {
        let app = App(names.map { Workspace(name: $0, tabs: [Self.tab("a"), Self.tab("b")]) }), draft = WorkspaceDraft()
        draft.load(app.host)
        return (draft, app)
    }

    private func settle(_ draft: WorkspaceDraft, _ app: App) async { await app.answers.settle { !draft.busy } }

    @Test func guardarUnoNuevoYActualizarlo() async {
        let (draft, app) = open()
        #expect(draft.selected == nil && !draft.canSave(anyTab: true) && !draft.canRemove)
        #expect(draft.note == AppPaths.tilde(WorkspaceLibrary.defaultURL.path))
        draft.name = "  Guardia "
        #expect(draft.canSave(anyTab: true) && !draft.canSave(anyTab: false))
        draft.save(app.host)
        await settle(draft, app)
        #expect(app.stored.workspaces.map(\.name) == ["Guardia"] && app.answers.asked.isEmpty)
        #expect(draft.selected == app.stored.workspaces[0].id && draft.note == L("✓ Espacio guardado"))
        // el elegido se actualiza, no se añade otro; y sólo si se acepta
        draft.name = "Noche"
        draft.save(app.host)
        await settle(draft, app)
        #expect(app.answers.asked.map(\.title) == [L("¿Actualizar este espacio?")] && app.stored.workspaces[0].name == "Guardia")
        app.answers.next = [(0, "")]
        draft.save(app.host)
        await settle(draft, app)
        #expect(app.stored.workspaces.map(\.name) == ["Noche"])
    }

    @Test func unNombreRepetidoNoSeGuarda() async {
        let (draft, app) = open("Guardia")
        draft.name = "guardia"
        draft.save(app.host)
        await settle(draft, app)
        #expect(app.stored.workspaces.count == 1 && draft.note.hasPrefix("✗ ") && draft.name == "guardia")
    }

    @Test func borrarYAbrir() async {
        let (draft, app) = open("Guardia", "Noche")
        draft.choose(app.stored.workspaces[1].id)
        #expect(draft.name == "Noche" && draft.canRemove)
        draft.open(app.host, replacing: true)
        await settle(draft, app)
        #expect(app.restored.map(\.name) == ["Noche"] && app.restored[0].replacing && app.finished == 1)
        app.answers.next = [(0, "")]
        draft.remove(app.host)
        await settle(draft, app)
        #expect(app.stored.workspaces.map(\.name) == ["Guardia"] && draft.selected == nil && draft.name.isEmpty)
    }

    /// Lo que ha guardado otra ventana mientras tanto no se pierde.
    @Test func seGuardaSobreLoUltimo() async {
        let (draft, app) = open()
        app.stored.workspaces.append(Workspace(name: "Otra", tabs: [Self.tab("a")]))
        draft.name = "Guardia"
        draft.save(app.host)
        await settle(draft, app)
        #expect(app.stored.workspaces.map(\.name) == ["Otra", "Guardia"])
    }

    @Test func siNoSePuedenLeerNoSeGuarda() {
        let app = App(), draft = WorkspaceDraft()
        app.failure = WorkspaceError("roto")
        draft.load(app.host)
        draft.name = "Guardia"
        #expect(draft.note == "roto" && !draft.canSave(anyTab: true))
    }

    @Test func alAbrirPreguntaPorLoQueFaltaYLoQueSeCierra() async {
        let manager = SessionManager(profiles: SSHConfigParser().parse("Host core-01\n  HostName 192.0.2.1\n"))
        let answers = Answers()
        var said: [String] = []
        func tabs(_ w: Workspace, replacing: Bool) async -> [WorkspaceTab]? {
            await w.tabsToOpen(replacing: replacing, anyTab: true, sessions: manager, ask: answers.ask) { said.append($0) }
        }
        let half = Workspace(name: "x", tabs: [Self.tab("core-01", session: true), Self.tab("borrada", session: true)])
        #expect(await tabs(half, replacing: true) == nil)
        #expect(answers.asked.map(\.title) == [L("Faltan sesiones del espacio")] && answers.asked[0].message == "borrada")
        answers.next = [(0, ""), (0, "")]
        #expect(await tabs(half, replacing: true)?.map(\.route.title) == ["core-01"])
        #expect(answers.asked.last?.title == L("¿Sustituir las pestañas abiertas?") && said.isEmpty)
        #expect(await tabs(Workspace(name: "x", tabs: [Self.tab("borrada", session: true)]), replacing: false) == nil)
        #expect(said == [L("✗ El espacio no tiene sesiones disponibles")])
    }

    @Test func elPanelOcultoVaExplicito() {
        let ssh = ConnectionRoute(title: "core-01", target: Endpoint(host: "192.0.2.10"))
        #expect(WorkspaceTab(open: UUID(), route: ssh, panel: nil).panel?.visible == false)
        #expect(WorkspaceTab(open: UUID(), route: .local(), panel: nil).panel == nil)
    }
}
