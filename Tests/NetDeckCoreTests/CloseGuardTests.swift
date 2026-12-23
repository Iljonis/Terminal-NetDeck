import Testing
@testable import NetDeckCore

@Suite struct CloseGuardTests {
    @Test func sinNadaQueCortarNoSePregunta() {
        #expect(CloseGuard.closingWindow(live: 0, isLast: true) == nil)
        #expect(CloseGuard.closingWindow(live: 0, isLast: false) == nil)
        #expect(CloseGuard.quitting(connections: 0) == nil)
    }

    @Test func laUltimaVentanaDiceQueSeSaleDeLaApp() throws {
        let ultima = try #require(CloseGuard.closingWindow(live: 3, isLast: true))
        let otra = try #require(CloseGuard.closingWindow(live: 3, isLast: false))
        #expect(ultima.title != otra.title)
        #expect(ultima.message != otra.message)
        #expect(ultima.message.contains("3"))
        #expect(otra.title.contains("3"))
        #expect(ultima.confirm == otra.confirm)
    }

    @Test func alSalirSeCuentanLasConexiones() throws {
        let una = try #require(CloseGuard.quitting(connections: 1))
        let cinco = try #require(CloseGuard.quitting(connections: 5))
        #expect(una.title == cinco.title)
        #expect(cinco.message.contains("5"))
        #expect(!una.message.contains("1"))
    }
}
