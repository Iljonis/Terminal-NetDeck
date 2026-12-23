import Foundation
@testable import NetDeckCore
import Testing

/// Las preguntas de un editor, contestadas por la prueba: el botón de cada una (y lo escrito), en orden.
@MainActor final class Answers {
    var next: [(button: Int, text: String)] = []
    var asked: [EditorAsk.Question] = []
    var ask: EditorAsk {
        EditorAsk { q in
            self.asked.append(q)
            // (sin respuesta preparada: el último botón, que es «Cancelar»)
            return self.next.isEmpty ? (q.buttons.count - 1, "") : self.next.removeFirst()
        }
    }

    /// Lo que un editor hace tras preguntar va en su propia tarea: se le deja acabar.
    func settle(_ done: @MainActor () -> Bool) async {
        for _ in 0..<1_000 where !done() { await Task.yield() }
    }
}

/// Las listas de equipos de las dos apps, sin su ventana.
@MainActor @Suite struct ListDraftTests {
    @MainActor final class App {
        var stored: ListLibrary
        var failure: Error?
        var answers = Answers()
        var opened: [JumpList] = []
        var finished = 0

        init(_ lists: [SavedList]) {
            stored = ListLibrary()
            for l in lists { _ = stored.upsert(l) }
        }

        var host: ListDraft.Host {
            .init(load: {
                if let failure = self.failure { throw failure }
                return self.stored
            }, store: { library in
                if let failure = self.failure { throw failure }
                self.stored = library
            }, sessions: {
                SessionManager(profiles: SSHConfigParser().parse("Host bastion\n  HostName 192.0.2.1\n  User tu.usuario\n"))
            }, credentials: { [.named("Red"), .device("tu.usuario", "192.0.2.9")] }, ask: answers.ask,
            finish: { self.finished += 1 }, run: { self.opened.append($0) })
        }
    }

    private func list(_ name: String, _ devices: [String] = ["192.0.2.10"]) -> SavedList {
        SavedList(name: name, jump: "bastion", user: "tu.usuario", credential: "Red", devices: devices)
    }

    private func open(_ lists: [SavedList]) -> (ListDraft, App) {
        let app = App(lists), draft = ListDraft()
        draft.load(app.host)
        return (draft, app)
    }

    @Test func conQueSeAbre() {
        let (draft, app) = open([list("acceso"), list("core", ["192.0.2.10", "192.0.2.11"])])
        #expect(draft.form.name == "acceso" && draft.form.devices == "192.0.2.10" && !draft.dirty && draft.canOpen)
        #expect(draft.options.map(\.label) == [L("(nueva, sin guardar)"), "acceso", "core"])
        #expect(app.stored.lists[1].summary == L("\(2) equipos") + "  ⟵ bastion")
        // sin listas: una nueva, con el primer salto que haya
        let (empty, _) = open([])
        #expect(empty.selected == nil && empty.form.jump == "bastion" && empty.hasName && !empty.dirty && !empty.canOpen)
    }

    @Test func siNoSePuedenLeerLoDice() {
        let app = App([list("core")]), draft = ListDraft()
        app.failure = CocoaError(.fileReadCorruptFile)
        draft.load(app.host)
        #expect(draft.message.hasPrefix("✗ ") && draft.library.lists.isEmpty && !draft.dirty)
    }

    @Test func cambiarDeListaPregunta() async {
        let (draft, app) = open([list("acceso"), list("core")])
        let core = app.stored.lists[1].id, acceso = app.stored.lists[0].id
        draft.form.user = "otro"
        // cancelar: ni se cambia de lista ni se pierde lo escrito
        draft.choose(core, app.host)
        await app.answers.settle { app.answers.asked.count == 1 }
        #expect(draft.selected == acceso && draft.form.user == "otro" && app.answers.asked.first?.buttons.count == 3)
        // guardar: se guarda y se cambia
        app.answers.next = [(0, "")]
        await app.answers.settle { app.answers.asked.count == 1 }
        #expect(await draft.leave(app.host))
        #expect(app.stored.lists[0].user == "otro" && !draft.dirty)
        draft.choose(core, app.host)
        await app.answers.settle { draft.selected == core }
        #expect(draft.selected == core && draft.form.name == "core")
        // descartar
        draft.form.user = "nadie"
        app.answers.next = [(1, "")]
        #expect(await draft.leave(app.host))
        #expect(app.stored.lists[1].user == "tu.usuario")
    }

    @Test func renombrarNoTocaLoDemas() async {
        let (draft, app) = open([list("core")])
        draft.form.devices += "\n192.0.2.11"
        app.answers.next = [(0, " troncal ")]
        draft.perform(.rename, app.host)
        await app.answers.settle { !app.answers.asked.isEmpty && draft.form.name == "troncal" }
        #expect(draft.form.name == "troncal" && app.stored.lists.map(\.name) == ["troncal"])
        // (los equipos nuevos siguen sin guardar)
        #expect(draft.dirty && app.stored.lists[0].devices == ["192.0.2.10"])
    }

    @Test func duplicarYBorrar() async {
        let (draft, app) = open([list("core")])
        draft.perform(.duplicate, app.host)
        await app.answers.settle { app.stored.lists.count == 2 }
        #expect(app.stored.lists.count == 2 && draft.selected == app.stored.lists.first { $0.name != "core" }?.id)
        // sin confirmar no se borra
        draft.perform(.remove, app.host)
        await app.answers.settle { !app.answers.asked.isEmpty }
        #expect(app.stored.lists.count == 2 && app.answers.asked.first?.destructive == 0)
        app.answers.next = [(0, "")]
        await app.answers.settle { false }          // (que acabe la acción de antes)
        draft.perform(.remove, app.host)
        await app.answers.settle { app.stored.lists.count == 1 }
        #expect(app.stored.lists.map(\.name) == ["core"] && draft.form.name == "core")
    }

    @Test func guardarAMedias() {
        let (draft, app) = open([])
        draft.form.name = "  "
        draft.form.devices = "192.0.2.10"
        #expect(!draft.save(app.host) && draft.message.hasPrefix("✗") && app.stored.lists.isEmpty)
        // si no se puede escribir el archivo, sigue constando como cambiada
        draft.form.name = "core"
        app.failure = CocoaError(.fileWriteNoPermission)
        #expect(!draft.save(app.host) && draft.dirty && draft.message.hasPrefix("✗"))
        app.failure = nil
        #expect(draft.save(app.host) && !draft.dirty && app.stored.lists.map(\.name) == ["core"])
        #expect(draft.selected == app.stored.lists[0].id)
    }

    @Test func abrir() {
        let (draft, app) = open([list("core")])
        draft.open(app.host, embedded: true)
        draft.open(app.host, embedded: true)        // (el segundo clic, mientras se cierra, no la abre dos veces)
        #expect(app.opened.map(\.name) == ["core"] && app.finished == 1)
        draft.load(app.host)
        // en Ajustes, con cambios, se abre sin cerrarlos
        draft.form.devices += "\n192.0.2.11"
        draft.open(app.host, embedded: true)
        #expect(app.opened.last?.devices.count == 2 && app.finished == 1 && draft.dirty && draft.message.hasPrefix("✓"))
        draft.form.jump = ""
        draft.open(app.host, embedded: false)
        #expect(app.opened.count == 2)              // (sin salto no hay lista que abrir)
    }

    @Test func importar() throws {
        let (draft, _) = open([list("core")])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("equipos-\(UUID()).csv")
        defer { try? FileManager.default.removeItem(at: url) }
        try "192.0.2.20;sede\n192.0.2.21;sede\n".write(to: url, atomically: true, encoding: .utf8)
        draft.importDevices(from: url)
        #expect(draft.form.devices == "192.0.2.10\n192.0.2.20\n192.0.2.21" && draft.dirty)
    }

    /// Quién es el dueño de la contraseña de la lista (la regla de usuario se aplica con él).
    @Test func laContrasenaDeLaLista() {
        let sessions = SessionManager(profiles: SSHConfigParser().parse("""
        Host bastion
          HostName 192.0.2.1
          User tu.usuario
        """))
        let known: [CredentialRef] = [.named("Red"), .device("otro", "192.0.2.9")]
        var l = list("core")
        #expect(l.jumpList(credentials: known, sessions: sessions).credential?.owners.contains("tu.usuario") == true)
        l.credential = CredentialRef.device("otro", "192.0.2.9").account
        #expect(l.jumpList(credentials: known, sessions: sessions).credential?.owners == ["otro"])
        l.credential = "no existe"
        #expect(l.jumpList(credentials: known, sessions: sessions).credential == nil)
    }
}
