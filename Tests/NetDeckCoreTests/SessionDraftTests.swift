import Foundation
@testable import NetDeckCore
import Testing

/// El gestor de sesiones de las dos apps, sin su ventana.
@MainActor @Suite struct SessionDraftTests {
    /// Lo que haría cada app: guardar en memoria y apuntar qué se abre.
    @MainActor final class App {
        var stored: [SessionFile] = []
        var failure: String?
        /// Lo que pasa mientras se guarda (el usuario sigue escribiendo).
        var during: () -> Void = {}
        var opened: [String] = []
        var finished = 0

        var host: SessionDraft.Host {
            .init(store: { file in
                self.during()
                if self.failure == nil { self.stored.append(file) }
                return self.failure
            }, sessions: {
                SessionManager(profiles: SSHConfigParser().parse(self.stored.last?.render() ?? ""))
            }, open: { self.opened.append($0.name) },
            openUnsaved: { self.opened.append("sin guardar: \($0.target.host)") },
            finish: { self.finished += 1 })
        }
    }

    private func session(_ name: String, _ group: String = "Core", host: String = "192.0.2.1") -> EditableSession {
        var s = EditableSession(group: group, name: name)
        s.host = host
        s.user = "tu.usuario"
        return s
    }

    /// Abierto con tres sesiones guardadas (y la app con ellas).
    private func open(_ focus: SessionDraft.Focus? = nil) -> (SessionDraft, App) {
        var file = SessionFile()
        file.sessions = [session("core-01"), session("acc-01", "Acceso", host: "192.0.2.2"), session("core-02", host: "192.0.2.3")]
        let app = App(), draft = SessionDraft()
        app.stored = [file]
        draft.load(file, focus: focus)
        return (draft, app)
    }

    @Test func conQueSeAbre() {
        #expect(open().0.session?.name == "core-01")
        #expect(open(.session("acc-01")).0.session?.name == "acc-01")
        #expect(open(.importing).0.importing)
        let (new, _) = open(.new(group: "Acceso", kind: .telnet))
        #expect(new.session?.group == "Acceso" && new.session?.kind == .telnet && new.session?.port == "23" && new.dirty)
        #expect(new.file.sessions.map(\.name) == ["core-01", "acc-01", "nueva", "core-02"])
        let (copy, _) = open(.duplicate("core-01"))
        #expect(copy.session?.name == "core-01-2" && copy.session?.host == "192.0.2.1" && copy.index == 1)
    }

    @Test func laLista() throws {
        let (draft, _) = open()
        #expect(draft.matching("192.0.2.3", in: "Core").map(\.name) == ["core-02"])
        #expect(draft.matching("  ", in: "Core").count == 2 && draft.matching("core", in: "Acceso").isEmpty)
        let ids = draft.file.sessions.map(\.id)
        draft.move(1)
        #expect(draft.matching("", in: "Core").map(\.name) == ["core-02", "core-01"] && draft.session?.name == "core-01")
        draft.drop(ids[1], onto: ids[0])
        #expect(draft.session?.name == "acc-01" && draft.session?.group == "Core")
        // Al borrar se elige la de al lado; sin ninguna, nada.
        for _ in 0..<3 { draft.remove(try #require(draft.selected)) }
        #expect(draft.session == nil && draft.file.sessions.isEmpty)
        draft.duplicate()
        #expect(draft.file.sessions.isEmpty)
    }

    /// Una guardada conserva su alias (la nombran saltos, favoritas y listas); una nueva lo saca del nombre.
    @Test func renombrar() {
        let (draft, _) = open()
        draft.rename("Core 01 Madrid")
        #expect(draft.session?.name == "core-01" && draft.session?.displayName == "Core 01 Madrid")
        draft.add(to: nil)
        draft.rename("Core 02 Madrid")
        #expect(draft.session?.name == "Core-02-Madrid" && draft.session?.displayName == "Core 02 Madrid")
    }

    @Test func alElegirContrasenaSeRellenaElUsuario() {
        let (draft, _) = open()
        draft.use("AD", users: CredentialUsers(["AD": "otro"]))
        #expect(draft.session?.credential == "AD" && draft.session?.user == "tu.usuario")
        draft.file.sessions[0].user = ""
        draft.use("AD", users: CredentialUsers(["AD": "otro"]))
        #expect(draft.session?.user == "otro")
    }

    @Test func guardarYConectar() async {
        let (draft, app) = open(.new(group: "Core"))
        draft.file.sessions[draft.index!].host = "192.0.2.9"
        await draft.save(connect: true, app.host)
        #expect(app.stored.count == 2 && app.opened == ["nueva"] && app.finished == 1 && !draft.dirty)
        // Sin cambios no se vuelve a escribir el archivo, pero se conecta.
        await draft.save(connect: true, app.host)
        #expect(app.stored.count == 2 && app.opened == ["nueva", "nueva"])
    }

    @Test func siNoSePuedeGuardarNoSeAbreNiSeCierra() async {
        let (draft, app) = open()
        draft.file.sessions[0].host = "192.0.2.9"
        app.failure = "sin permiso"
        await draft.save(connect: true, app.host)
        #expect(app.opened.isEmpty && app.finished == 0 && draft.dirty && draft.message == "✗ sin permiso" && !draft.gate.saving)
        #expect(await !draft.leave(app.host) { 0 })
    }

    /// Lo escrito mientras se guardaba sigue ahí, sin guardar: ni se cierra ni se pierde.
    @Test func cambiosMientrasSeGuarda() async {
        let (draft, app) = open()
        draft.file.sessions[0].host = "192.0.2.9"
        app.during = {
            #expect(draft.gate.saving)
            draft.connect(app.host)                             // (no: se está guardando)
            draft.file.sessions[0].host = "192.0.2.10"
        }
        #expect(await !draft.leave(app.host) { 0 })
        #expect(app.opened.isEmpty && draft.dirty && app.stored.last?.sessions[0].host == "192.0.2.9")
        app.during = {}
        #expect(await draft.leave(app.host) { 0 })
        #expect(app.stored.last?.sessions[0].host == "192.0.2.10")
    }

    @Test func conectarSinGuardar() {
        let (draft, app) = open()
        draft.connect(app.host)
        #expect(app.opened == ["core-01"] && app.finished == 1)
        draft.file.sessions[0].host = "192.0.2.9"
        draft.connect(app.host)
        #expect(app.opened.last == "sin guardar: 192.0.2.9" && app.finished == 1 && app.stored.count == 1 && draft.dirty)
    }

    @Test func alSalirSoloPreguntaConCambios() async {
        let (draft, app) = open()
        var asked = 0
        #expect(await draft.leave(app.host) { asked += 1; return 2 })
        draft.duplicate()
        #expect(await !draft.leave(app.host) { asked += 1; return 2 })
        #expect(await draft.leave(app.host) { asked += 1; return 1 })
        #expect(asked == 2 && app.stored.count == 1)
    }

    @Test func importarYExportar() throws {
        let (draft, _) = open(.importing)
        draft.take([session("nuevo-01"), session("nuevo-02")])
        #expect(!draft.importing && draft.session?.name == "nuevo-01" && draft.file.sessions.count == 5)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        draft.export(groups: ["Acceso"], csv: false) { dir.appendingPathComponent($0) }
        let written = try #require(FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).first)
        #expect(try String(contentsOf: written, encoding: .utf8).contains("acc-01"))
        draft.export(groups: ["No hay"], csv: true) { _ in Issue.record("no hay nada que exportar"); return nil }
        #expect(draft.message.hasPrefix("✗"))
        #expect(draft.read(written).sessions.isEmpty)           // (la única que lleva ya está)
    }

    @Test func laSegundaLinea() {
        var s = session("core-01")
        #expect(s.endpoint(here: "Este Mac") == "tu.usuario@192.0.2.1")
        (s.port, s.jump) = ("2222", "bastion")
        s.kind = .sftp
        #expect(s.endpoint(here: "Este Mac") == "tu.usuario@192.0.2.1:2222  ⟵ bastion · SFTP")
        #expect(s.importedEndpoint == "tu.usuario@192.0.2.1:2222 ⟵ bastion · SFTP")
        s.kind = .local
        #expect(s.endpoint(here: "Este Mac") == "Este Mac")
    }

    // MARK: las opciones del formulario

    @Test func elSaltoEscritoAManoSeConserva() {
        let (draft, _) = open()
        var s = draft.file.sessions[0]
        #expect(draft.jumps(of: s).map(\.value) == ["", "acc-01", "core-02"])
        s.jump = "tu.usuario@192.0.2.50"
        #expect(draft.jumps(of: s).map(\.value) == ["", "tu.usuario@192.0.2.50", "acc-01", "core-02"])
    }

    @Test func conQueContrasenaEntra() {
        let (draft, _) = open()
        var s = draft.file.sessions[0]
        let device = CredentialRef.device("tu.usuario", "192.0.2.1"), byDefault = DefaultCredential(name: "AD", user: "tu.usuario")
        func password(_ known: [CredentialRef]) -> SessionPassword { draft.password(of: s, known: known, byDefault: byDefault) }

        // Sin elegir ninguna: la predeterminada (de ese usuario); la propia del equipo va antes, y antes aún la del grupo.
        var p = password([.named("AD")])
        #expect(p.own.map(\.value) == ["", "AD"] && p.own[0].label.contains("AD") && p.assigned == nil && !p.missing)
        p = password([.named("AD"), device])
        #expect(!p.own[0].label.contains("AD") && p.assigned == device && !p.missing)
        draft.file.groupCredentials["Core"] = "del-grupo"
        p = password([.named("AD"), device])
        #expect(p.own.map(\.value) == ["", "-", "AD"] && p.own[0].label.contains("del-grupo"))
        #expect(p.assigned == .named("del-grupo") && p.missing && p.group.map(\.value) == ["", "del-grupo", "AD"])
        s.credential = "-"
        #expect(password([device]).assigned == device)
        // Elegida y borrada del Llavero: sigue en la lista, para que se vea cuál era.
        s.credential = "vieja"
        p = password([.named("AD")])
        #expect(p.own.map(\.value) == ["", "vieja", "AD"] && p.assigned == .named("vieja") && p.missing)
    }

    @Test func loQueNoEstaEnLasListasSigueElegido() {
        let base = TerminalProfile.Inherited(theme: "Papel", font: "Menlo", size: 13, lineSpacing: 1.2, scrollback: 5_000)
        var p = TerminalProfile()
        #expect(p.themeOptions(base, all: []).map(\.value) == [""] && p.fontOptions(base, installed: ["Menlo"]).map(\.value) == ["", "Menlo"])
        #expect(p.sizeOptions(base)[0].label.contains("13") && p.scrollbackOptions(base).map(\.value) == [0] + TerminalHistory.options)
        (p.theme, p.fontFamily, p.lineSpacing, p.scrollback) = ("uno-mio", "Otra", 1.07, 7_777)
        #expect(p.themeOptions(base, all: []).map(\.value) == ["", "uno-mio"])
        #expect(p.fontOptions(base, installed: ["Menlo"]).map(\.value) == ["", "Otra", "Menlo"])
        #expect(p.spacingOptions(base).last?.value == 1.07 && p.scrollbackOptions(base).last?.value == 7_777)
    }

    @Test func loQueSeDiceDelNombre() {
        var s = session("core-01")
        #expect(s.nameNote == nil && !s.hasAdvanced)
        s.label = "Core 01 Madrid"
        #expect(s.nameNote?.isProblem == false)
        s.name = "core 01"
        #expect(s.nameNote?.isProblem == true)
        s.name = " "
        #expect(s.nameNote?.isProblem == true)
    }
}
