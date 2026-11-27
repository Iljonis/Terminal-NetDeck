import Foundation
import Testing
@testable import NetDeckCore

/// Nombres de sesión con espacios: el «Host» sigue siendo un alias válido para ssh y el nombre que se ve va en
/// «# @nombre». Los archivos sin la anotación se leen y se escriben igual que antes.
@Suite struct NombresConEspaciosTests {
    private let base = """
        # @grupo Saltos
        Host bastion
            HostName 192.0.2.1
            User tu.usuario

        # @grupo Core
        Host core-01
            HostName 192.0.2.11
            ProxyJump bastion
        """

    @Test func unAliasValidoSigueSiendoElNombre() {
        var s = EditableSession(name: "nueva")
        s.setDisplayName("core-02")
        #expect(s.name == "core-02" && s.label.isEmpty && s.displayName == "core-02")
        s.setDisplayName("")                                       // (vacío: sin alias inventado, falta el nombre)
        #expect(s.name.isEmpty && s.label.isEmpty)
    }

    @Test func conEspaciosGuardaElNombreYSacaElAlias() {
        var s = EditableSession(name: "nueva")
        s.setDisplayName("Core 01 Madrid")
        #expect(s.label == "Core 01 Madrid" && s.name == "Core-01-Madrid" && s.displayName == "Core 01 Madrid")
        s.setDisplayName("Cádiz *core* 2 ")                        // (el espacio del final se puede escribir)
        #expect(s.displayName == "Cádiz *core* 2 " && EditableSession.isValidName(s.name))
        s.setDisplayName("Core 01 Madrid", taken: ["core-01-madrid", "core-01-madrid-2"])
        #expect(s.name == "Core-01-Madrid-3")
    }

    @Test func elAliasNoRepiteOtraSesionPeroSiElSuyo() {
        var f = SessionFile(text: base)
        f.setDisplayName("Core 01", at: 1)                         // (el suyo, «core-01», no cuenta como ocupado)
        #expect(f.sessions[1].name == "Core-01" && f.problems().isEmpty)
        f.setDisplayName("Bastion ", at: 1)
        #expect(f.sessions[1].name == "Bastion-2" && f.sessions[1].label == "Bastion ")
    }

    /// Una sesión ya guardada: renombrarla sólo cambia lo que se ve; el alias (al que apuntan saltos, favoritas,
    /// listas y túneles) se queda.
    @Test func renombrarUnaGuardadaNoCambiaSuAlias() {
        var f = SessionFile(text: base)
        f.setDisplayName("Core 01 Madrid", at: 1, keepAlias: true)
        #expect(f.sessions[1].name == "core-01" && f.sessions[1].label == "Core 01 Madrid" && f.problems().isEmpty)
        f.setDisplayName("core-02", at: 1, keepAlias: true)                 // (aunque valga como alias)
        #expect(f.sessions[1].name == "core-01" && f.sessions[1].displayName == "core-02")
        f.setDisplayName("core-01", at: 1, keepAlias: true)                 // (volver al alias: sin «# @nombre»)
        #expect(f.sessions[1].label.isEmpty && f.sessions[1].displayName == "core-01")
        #expect(f.sessions[1].savedLabel == nil && f.render().contains("\nHost core-01\n    HostName"))
        // una nueva (sin alias todavía) sí lo saca del nombre
        var nueva = EditableSession(name: "")
        nueva.setDisplayName("Core 09 Sevilla", keepAlias: true)
        #expect(nueva.name == "Core-09-Sevilla")
    }

    @Test func seEscribeYSeLeeComoAnotacion() {
        var f = SessionFile(text: base)
        f.setDisplayName("Core 01 Madrid ", at: 1)
        let text = f.render()
        #expect(text.contains("\nHost Core-01-Madrid\n    # @nombre Core 01 Madrid\n"))   // (sin el espacio del final)
        let again = SessionFile(text: text)
        #expect(again.sessions[1].label == "Core 01 Madrid" && again.sessions[1].name == "Core-01-Madrid")
        #expect(again.render() == text)
        let p = SSHConfigParser().parse(text)
        #expect(p.map(\.displayName) == ["bastion", "Core 01 Madrid"] && p[1].name == "Core-01-Madrid")
    }

    @Test func losArchivosSinAnotacionNoCambian() {
        let f = SessionFile(text: base)
        #expect(f.sessions.allSatisfy { $0.label.isEmpty })
        #expect(!f.render().contains("\n    # @nombre"))
        #expect(SessionFile(text: f.render()).render() == f.render())
        // (un «# @nombre» igual al alias no se repite al guardar)
        let igual = SessionFile(text: "Host core-01\n    # @nombre core-01\n    HostName 192.0.2.11\n")
        #expect(igual.sessions[0].label.isEmpty && !igual.render().contains("\n    # @nombre"))
    }

    @MainActor @Test func laPestanaMuestraElNombreYLasReferenciasUsanElAlias() throws {
        var f = SessionFile(text: base)
        f.setDisplayName("Core 01 Madrid", at: 1)
        f.sessions.append(EditableSession(group: "Core", name: "core-02"))
        f.sessions[2].host = "192.0.2.12"
        f.sessions[2].jump = "Core-01-Madrid"                     // (los saltos nombran el alias)
        let m = SessionManager(profiles: SSHConfigParser().parse(f.render()))
        let core = try #require(m.profile(named: "Core-01-Madrid"))
        let r = try m.route(to: core)
        #expect(r.title == "Core 01 Madrid" && r.sessionName == "Core-01-Madrid" && r.alias == "Core-01-Madrid")
        let detras = try m.route(to: try #require(m.profile(named: "core-02")))
        #expect(detras.configJumps == ["Core-01-Madrid"])
        // (conexión rápida: por el alias o por el nombre que se ve, sin mirar mayúsculas)
        #expect(m.profile(typed: " core 01 madrid ")?.name == "Core-01-Madrid")
        #expect(m.profile(typed: "Core-01-Madrid")?.name == "Core-01-Madrid")
        #expect(m.profile(typed: "Core 02") == nil)
        // (buscar en la lista: también por el nombre)
        #expect(core.matches("01 mad") && core.matches("core-01-") && !core.matches("bastion"))
    }

    @Test func problemasDelNombre() {
        var f = SessionFile(text: base)
        f.setDisplayName("-oProxyCommand=x y", at: 1)
        #expect(EditableSession.isValidName(f.sessions[1].name))
        #expect(f.problems().count == 1)                           // (empieza por «-»: no se guarda)
        f.sessions[1].label = "Core\nHost *"
        #expect(!f.problems().isEmpty)                             // (un salto de línea abriría otro bloque)
        f.sessions[1].label = ""
        f.sessions[1].notes = ["@nombre Otro"]
        #expect(!f.problems().isEmpty)
    }

#if !os(Windows)
    @Test func sshLoDaPorBueno() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        var f = SessionFile(text: base)
        f.setDisplayName("Core 01 * Madrid!", at: 1)
        #expect(f.save(to: dir.appendingPathComponent("ssh_config")) == nil)
    }
#endif

    @Test func alImportarSeConservaElNombreOriginal() {
        let found = [
            SessionImporter.Found(group: "MobaXterm", original: "Salto Madrid", host: "192.0.2.1", user: "tu.usuario",
                                  ref: "Salto Madrid"),
            SessionImporter.Found(group: "MobaXterm", original: "Router Core 1", host: "192.0.2.11", jump: "Salto Madrid"),
            SessionImporter.Found(group: "MobaXterm", original: "core-01", host: "192.0.2.12"),
        ]
        let (s, _) = SessionImporter.prepare(found, existing: [EditableSession(name: "core-01")])
        #expect(s.map(\.name) == ["Salto-Madrid", "Router-Core-1", "core-01-2"])
        #expect(s.map(\.label) == ["Salto Madrid", "Router Core 1", ""])
        #expect(s[1].jump == "Salto-Madrid" && s[2].summary == "core-01")
    }

    @Test func exportarEImportarConservaNombreYSaltos() throws {
        var f = SessionFile(text: base)
        f.setDisplayName("Salto Madrid", at: 0)
        f.sessions[1].jump = f.sessions[0].name
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try SessionExport.json(f.sessions).write(to: url)
        let r = SessionImporter.read(url, existing: [])
        #expect(r.sessions.map(\.displayName) == ["Salto Madrid", "core-01"])
        #expect(r.sessions[1].jump == r.sessions[0].name)
    }
}
