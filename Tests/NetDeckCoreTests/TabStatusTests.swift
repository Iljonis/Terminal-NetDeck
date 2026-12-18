import Testing
@testable import NetDeckCore

@Suite struct TabStatusTests {
    @Test func unaPestanaCerradaEsRojaAunqueHayaSidoConectada() {
        #expect(TabStatus.terminal(exited: true, connected: true, passwordNotice: false) == .closed)
        #expect(TabStatus.terminal(exited: true, connected: false, passwordNotice: true) == .closed)
    }

    @Test func hastaElPromptEstaConectando() {
        #expect(TabStatus.terminal(exited: false, connected: false, passwordNotice: false) == .connecting)
    }

    @Test func conAvisoDeContrasenaPideContrasena() {
        #expect(TabStatus.terminal(exited: false, connected: true, passwordNotice: true) == .needsPassword)
        #expect(TabStatus.terminal(exited: false, connected: true, passwordNotice: false) == .connected)
    }

    @Test func losColoresSonLosDelTema() {
        let t = Theme.builtIn
        #expect(TabStatus.connected.color(t) == t.good)
        #expect(TabStatus.connecting.color(t) == t.warning)
        #expect(TabStatus.needsPassword.color(t) == t.warning)
        #expect(TabStatus.failed.color(t) == t.bad)
        #expect(TabStatus.closed.color(t) == t.bad)
    }

    @Test func cadaEstadoTienePalabras() {
        let todos: [TabStatus] = [.connected, .connecting, .needsPassword, .failed, .closed]
        #expect(Set(todos.map(\.text)).count == todos.count)
    }
}
