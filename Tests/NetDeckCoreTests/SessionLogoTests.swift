import Foundation
import Testing
@testable import NetDeckCore

struct SessionLogoTests {
    @Test func cadaDibujoSeLeeEntero() {
        for logo in SessionLogo.allCases {
            let steps = logo.steps
            #expect(steps.count == logo.path.count(where: \.isLetter), "\(logo.id)")
            guard case .move = steps.first, case .close = steps.last else {
                Issue.record("\(logo.id): no empieza en move o no acaba en close"); continue
            }
            // (los puntos del dibujo, dentro de la rejilla; los de control de las curvas del radio se salen un poco)
            for step in steps {
                let (on, control): ([CGPoint], [CGPoint]) = switch step {
                case .move(let a), .line(let a): ([a], [])
                case .curve(let c1, let c2, let a): ([a], [c1, c2])
                case .close: ([], [])
                }
                #expect(on.allSatisfy { (0...16).contains($0.x) && (0...16).contains($0.y) }, "\(logo.id)")
                #expect(control.allSatisfy { (-0.2...16.2).contains($0.x) && (-0.2...16.2).contains($0.y) }, "\(logo.id)")
            }
        }
        #expect(Set(SessionLogo.allCases.map(\.id)).count == SessionLogo.allCases.count)
        #expect(Set(SessionLogo.allCases.map(\.name)).count == SessionLogo.allCases.count)
    }

    @Test func automaticoSegunLaConexion() {
        let expected: [SessionProfile.Transport: SessionLogo] = [
            .ssh: .terminal, .telnet: .puerto, .sftp: .archivos, .ftp: .nas, .serial: .consola, .local: .portatil]
        for kind in SessionProfile.Transport.allCases { #expect(SessionLogo.automatic(kind, jump: false) == expected[kind]) }
        #expect(SessionLogo.automatic(.ssh, jump: true) == .salto)
    }

    @Test func vaYVuelvePorElArchivo() throws {
        var s = EditableSession(name: "core-01")
        s.host = "192.0.2.11"
        var file = SessionFile()
        file.sessions = [s]
        #expect(!file.render().contains("\n    # @logo"))
        s.logo = "router"
        #expect(s != file.sessions[0])                          // (si no, el editor no vería el cambio)
        file.sessions = [s]
        let text = file.render()
        #expect(text.contains("    # @logo router\n"))
        #expect(SessionFile(text: text).sessions == [s])
        let p = try #require(SSHConfigParser().parse(text).first)
        #expect(p.logo == "router" && p.shownLogo == .router)
    }

    @Test func unoDesconocidoSeConservaYEnsenaElAutomatico() throws {
        let file = SessionFile(text: "Host core-01\n  # @logo dron\n  # @logo router\n  ProxyJump bastion\n")
        let s = try #require(file.sessions.first)
        #expect(s.logo == "dron" && s.shownLogo == .salto && s.notes.isEmpty)
        #expect(file.render().contains("# @logo dron\n"))
        let p = try #require(SSHConfigParser().parse(file.render()).first)
        #expect(p.logo == "dron" && p.shownLogo == .salto)
    }

    @Test func unSaltoDeLineaNoLlegaAlArchivo() {
        var s = EditableSession(group: "Core", name: "core-01")
        s.logo = "router\n    ProxyCommand x"
        var f = SessionFile(text: "# @grupo Core\n")
        f.sessions.append(s)
        #expect(!f.problems().isEmpty)
        f.sessions[0].logo = "router"
        #expect(f.problems().isEmpty, "\(f.problems())")
    }

    @Test func elJSONLoConservaYDescartaLoQueNoEsUnId() throws {
        var good = EditableSession(name: "core-01"), bad = EditableSession(name: "core-02")
        good.host = "192.0.2.11"
        good.logo = "switch-l3"
        bad.host = "192.0.2.12"
        bad.logo = "router\n    ProxyCommand mal"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("netdeck-logo-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try SessionExport.json([good, bad]).write(to: url)
        let logos = SessionImporter.read(url, existing: []).sessions.map(\.logo)
        #expect(logos == ["switch-l3", ""])
    }
}
