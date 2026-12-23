import Foundation
import Testing
@testable import NetDeckCore

@Suite struct OpenTabsStoreTests {
    private static func route(_ host: String) -> ConnectionRoute {
        ConnectionRoute(title: host, target: Endpoint(user: "tu.usuario", host: host))
    }

    private static func window(_ host: String, owner: String?) -> OpenWindows.Window {
        OpenWindows.Window(tabs: [route(host)], owner: owner)
    }

    private static func hosts(_ windows: OpenWindows) -> [String] { windows.tabs.map(\.target.host) }

    private static func store() throws -> (OpenTabsStore, URL) {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("abiertas-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (OpenTabsStore(url: dir.appendingPathComponent("abiertas.json")), dir)
    }

    @Test func alGuardarSeRespetanLasOtrasCopiasAbiertas() {
        let saved = OpenWindows(windows: [Self.window("192.0.2.1", owner: "a"), Self.window("192.0.2.2", owner: "b"),
                                          Self.window("192.0.2.3", owner: "cerrada")])
        let now = saved.replacing(owner: "b", with: [Self.window("192.0.2.4", owner: "b")], keepingClosed: true,
                                  isAlive: { $0 != "cerrada" })
        #expect(Self.hosts(now) == ["192.0.2.1", "192.0.2.4"])
    }

    @Test func sinNadaPropioLoDeLaUltimaVezSeQuedaHastaReabrirlo() {
        let saved = OpenWindows(windows: [Self.window("192.0.2.3", owner: nil)])
        #expect(Self.hosts(saved.replacing(owner: "b", with: [], keepingClosed: true, isAlive: { _ in false }))
                == ["192.0.2.3"])
        #expect(saved.replacing(owner: "b", with: [], keepingClosed: false, isAlive: { _ in false }).isEmpty)
    }

    @Test func alCerrarUnaCopiaSusPestanasNoVuelven() {
        let saved = OpenWindows(windows: [Self.window("192.0.2.1", owner: "a"), Self.window("192.0.2.2", owner: "b")])
        let now = saved.replacing(owner: "b", with: [], keepingClosed: false, isAlive: { _ in true })
        #expect(Self.hosts(now) == ["192.0.2.1"])
    }

    @Test func seLeeLoEscritoConSusVentanas() throws {
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        let suelta = OpenWindows.Window(tabs: [Self.route("192.0.2.9")], frame: CGRect(x: 10, y: 20, width: 800, height: 600),
                                        owner: "a", detached: true, maximized: false)
        store.save(OpenWindows(windows: [Self.window("192.0.2.1", owner: "a"), suelta]), keepingIfEmpty: false)
        #expect(store.read().windows.count == 2)
        #expect(store.read().windows.last == suelta)
        store.save(OpenWindows(), keepingIfEmpty: true)
        #expect(!store.read().isEmpty)
        store.save(OpenWindows(), keepingIfEmpty: false)
        #expect(store.read().isEmpty)
    }

    /// El Mac no usa esos campos: su archivo queda como antes.
    @Test func sinDatosDeWindowsElArchivoNoCambia() throws {
        let data = try OpenWindows(windows: [OpenWindows.Window(tabs: [Self.route("192.0.2.1")])]).encoded()
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("dueño") && !text.contains("suelta") && !text.contains("maximizada"))
    }

    @Test func lasALoopbackNoSeGuardanAlActualizar() throws {
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        store.update(owner: "a", with: [Self.window("127.0.0.1", owner: "a"), Self.window("192.0.2.1", owner: "a")],
                     keepingClosed: false, isAlive: { _ in true })
        #expect(Self.hosts(store.read()) == ["192.0.2.1"])
    }

    @Test func laPeticionDeReabrirSeGastaYCaduca() throws {
        let (store, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        let hora = Date(timeIntervalSince1970: 1_000_000)
        #expect(!store.consumeReopenRequest(now: hora))
        store.requestReopen(now: hora)
        #expect(store.consumeReopenRequest(now: hora.addingTimeInterval(60)))
        #expect(!store.consumeReopenRequest(now: hora.addingTimeInterval(61)))
        store.requestReopen(now: hora)
        #expect(!store.consumeReopenRequest(now: hora.addingTimeInterval(3600)))
    }

    @Test func laPosicionDeLaVentanaSeRecuerda() throws {
        let (_, dir) = try Self.store()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("ventana.json")
        #expect(SavedPlacement.read(from: url) == nil)
        let place = SavedPlacement(frame: CGRect(x: 1, y: 2, width: 900, height: 700), maximized: true)
        place.write(to: url)
        #expect(SavedPlacement.read(from: url) == place)
    }
}
