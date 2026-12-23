import Foundation
import Testing
@testable import NetDeckCore

@Suite struct TunnelEditingTests {
    private func library() -> TunnelLibrary {
        TunnelLibrary(tunnels: [Tunnel(name: "web", session: "core-01", targetHost: "192.0.2.10")])
    }

    @Test func elNuevoUsaLaPrimeraSesionYUnNombreLibre() {
        let t = library().blankTunnel(sessionNames: ["bastion", "core-01"])
        #expect(t.session == "bastion")
        #expect(t.targetHost == "192.0.2.10")
        #expect(library().tunnels.allSatisfy { $0.name != t.name })
        #expect(library().blankTunnel(sessionNames: []).session.isEmpty)
    }

    @Test func duplicarCambiaElIdYElNombre() {
        let lib = library()
        let copy = lib.duplicate(lib.tunnels[0])
        #expect(copy.id != lib.tunnels[0].id)
        #expect(copy.name != "web")
        #expect(copy.session == "core-01")
        #expect(lib.problem(saving: copy) == nil)
    }

    @Test func noSeGuardanDosConElMismoNombre() {
        var other = Tunnel(name: " WEB ", session: "core-01", targetHost: "192.0.2.11")
        #expect(library().problem(saving: other) != nil)
        other.name = "otra"
        #expect(library().problem(saving: other) == nil)
    }

    @Test func guardarSustituyeElSuyoOLoAnade() {
        let lib = library()
        var same = lib.tunnels[0]
        same.name = "  intranet  "
        #expect(lib.saving(same).tunnels.map(\.name) == ["intranet"])
        let new = Tunnel(name: "otra", session: "core-01", targetHost: "192.0.2.11")
        #expect(lib.saving(new).tunnels.map(\.name) == ["web", "otra"])
    }

    @Test func alElegirUnCaminoSeBorraElOtro() {
        var t = Tunnel(name: "web", session: "core-01", server: "tu.usuario@192.0.2.10", jump: "bastion")
        t.chooseBySession(true)
        #expect(t.server.isEmpty && t.jump.isEmpty && t.session == "core-01")
        t.server = "tu.usuario@192.0.2.10"
        t.jump = "bastion"
        t.chooseBySession(false)
        #expect(t.session.isEmpty && t.jump == "bastion")
    }

    @Test func elResumenDiceQueEscuchaYPorDonde() {
        var t = Tunnel(name: "web", session: "core-01", listenPort: 8080, targetHost: "192.0.2.10", targetPort: 80)
        #expect(t.summary == "L 127.0.0.1:8080 → 192.0.2.10:80 · core-01")
        t.kind = .dynamic
        t.session = ""
        t.server = "tu.usuario@192.0.2.9"
        #expect(t.summary == "SOCKS 127.0.0.1:8080 · tu.usuario@192.0.2.9")
    }
}
