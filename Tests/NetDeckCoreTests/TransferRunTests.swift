import Foundation
import Testing
@testable import NetDeckCore

/// La fila de «TRANSFERENCIAS» (la misma en el Mac y en Windows): estado, barra y texto.
@Suite struct TransferStatusTests {
    let bytes: (Int64) -> String = { "\($0) B" }

    @Test func textoDeCadaEstado() {
        var s = TransferStatus()
        #expect(s.detail(bytes: bytes) == L("en cola"))
        #expect(s.bar == 0 && !s.finished)
        s.state = .running
        s.total = 400
        s.done = 100
        s.started = Date(timeIntervalSince1970: 0)
        #expect(s.detail(now: Date(timeIntervalSince1970: 0.2), bytes: bytes) == "100 B / 400 B")      // (sin velocidad aún)
        #expect(s.detail(now: Date(timeIntervalSince1970: 2), bytes: bytes) == "100 B / 400 B · 50 B/s")
        #expect(s.bar == 0.25)
        s.finishedFile(upTo: 400, verified: true)
        s.state = .done
        #expect(s.detail(bytes: bytes) == L("✓ \("400 B") · \(1) archivos") + L(" · MD5 ✓"))
        s.state = .failed("sin sitio")
        #expect(s.detail(bytes: bytes) == "✗ sin sitio" && s.state.failure == "sin sitio")
        s.state = .cancelled
        #expect(s.detail(bytes: bytes) == L("cancelada"))
    }

    /// Un aviso de progreso que llega tarde no hace retroceder lo contado; acabada sin total, la barra va llena.
    @Test func noRetrocedeYAcabadaVaLlena() {
        var s = TransferStatus()
        s.done = 900
        s.finishedFile(upTo: 500, verified: false)
        #expect(s.done == 900 && s.files == 1 && s.verified == 0)
        s.state = .done
        #expect(s.fraction == nil && s.bar == 1)
        s.total = 0
        #expect(s.fraction == 1)
    }

    /// Como mucho 30: se van las acabadas más antiguas (al final de la lista), nunca las que siguen en marcha.
    @Test func laColaQuitaLasAcabadasMasAntiguas() {
        var jobs = (0..<5).map { (id: $0, finished: $0 != 4) }          // (la 4, la más antigua, sigue en marcha)
        TransferQueue.trim(&jobs, limit: 3) { $0.finished }
        #expect(jobs.map(\.id) == [0, 1, 4])
        var pocas = [(id: 0, finished: true)]
        TransferQueue.trim(&pocas, limit: 3) { $0.finished }
        #expect(pocas.count == 1)
    }
}

/// Elegir filas con clic, Ctrl/⌘ y Mayús (las mismas reglas en las dos apps).
@Suite struct RemoteSelectionTests {
    let rows = ["/a", "/b", "/c", "/d", "/e"]

    @Test func clicSumaYRango() {
        var s = RemoteSelection()
        s.click("/b", rows: rows, adding: false, extending: false)
        #expect(s.paths == ["/b"])
        s.click("/d", rows: rows, adding: false, extending: true)
        #expect(s.paths == ["/b", "/c", "/d"])
        s.click("/a", rows: rows, adding: false, extending: true)               // (desde la misma: /b, no /d)
        #expect(s.paths == ["/a", "/b"])
        s.click("/e", rows: rows, adding: true, extending: false)
        #expect(s.paths == ["/a", "/b", "/e"] && s.anchor == "/e")
        s.click("/a", rows: rows, adding: true, extending: true)                // (Ctrl manda: quita)
        #expect(s.paths == ["/b", "/e"])
        s.click("/c", rows: rows, adding: false, extending: false)
        #expect(s.paths == ["/c"] && s.count == 1)
    }

    /// Mayús con una fila de partida que ya no se ve: un clic normal.
    @Test func rangoSinPartidaEsClic() {
        var s = RemoteSelection(["/x"], anchor: "/x")
        s.click("/c", rows: rows, adding: false, extending: true)
        #expect(s.paths == ["/c"] && s.anchor == "/c")
        s.keep(["/a"])
        #expect(s.isEmpty && s.anchor == nil)
        let entries = rows.map { RemoteEntry(name: String($0.dropFirst()), path: $0, kind: .file) }
        s = RemoteSelection(["/d", "/b"])
        #expect(s.entries(in: entries).map(\.path) == ["/b", "/d"])
    }
}

@Suite struct RemoteTreeTests {
    func e(_ path: String, _ kind: RemoteEntry.Kind = .file) -> RemoteEntry {
        RemoteEntry(name: RemotePath.name(path), path: path, kind: kind)
    }

    /// Debajo de cada carpeta desplegada, lo leído de ella (con el mismo orden y filtro); las plegadas, sin hijos.
    @Test func filasDelArbol() {
        let top = [e("/z.cfg"), e("/etc", .directory), e("/var", .directory)]
        let children = ["/etc": [e("/etc/b.cfg"), e("/etc/.oculto"), e("/etc/ssh", .directory)],
                        "/etc/ssh": [e("/etc/ssh/sshd_config")], "/var": [e("/var/log", .directory)]]
        let rows = RemoteListing().tree(top, expanded: ["/etc", "/etc/ssh"], children: children)
        #expect(rows.map(\.entry.path) == ["/etc", "/etc/ssh", "/etc/ssh/sshd_config", "/etc/b.cfg", "/var", "/z.cfg"])
        #expect(rows.map(\.depth) == [0, 1, 2, 1, 0, 0])
    }
}

/// FTP va sin cifrar: sólo la de usuario@equipo o la con nombre de la sesión; nunca otra (las mismas en las dos apps).
@Suite @MainActor struct FTPLoginTests {
    let sessions = SessionManager(profiles: SSHConfigParser().parse(
        "Host ftp-core\n  # @tipo ftp\n  # @clave ftp-core\n  HostName 192.0.2.30\n  User tu.usuario\nHost ftp-suelto\n  # @tipo ftp\n  HostName 192.0.2.31\n"))

    @Test func soloLaDelEquipoOLaDeLaSesion() async {
        let route = ConnectionRoute(title: "ftp-core", target: Endpoint(host: "192.0.2.30"), transport: .ftp, sessionName: "ftp-core")
        let user = FTPLogin.user(route, sessions: sessions)
        #expect(user == "tu.usuario")
        #expect(FTPLogin.saveTarget(route, user: user, sessions: sessions) == .named("ftp-core"))
        let candidates = FTPLogin.candidates(route, user: user, sessions: sessions)
        #expect(Set(candidates.map(\.ref)) == [.named("ftp-core"), .device("tu.usuario", "192.0.2.30")])
        let store = MemoryCredentialStore([.named("AD"): "otra", .device("tu.usuario", "192.0.2.30"): "secreto"])
        let found = await FTPLogin.saved(candidates, user: user, host: "192.0.2.30", store: store, policy: CredentialPolicy())
        #expect(found?.ref == .device("tu.usuario", "192.0.2.30") && found?.password == "secreto")

        let suelto = ConnectionRoute(title: "ftp-suelto", target: Endpoint(user: "bastion", host: "192.0.2.31"), transport: .ftp,
                                     sessionName: "ftp-suelto")
        #expect(FTPLogin.saveTarget(suelto, user: "bastion", sessions: sessions) == .device("bastion", "192.0.2.31"))
        let ninguna = await FTPLogin.saved(FTPLogin.candidates(suelto, user: "bastion", sessions: sessions), user: "bastion",
                                           host: "192.0.2.31", store: store, policy: CredentialPolicy())
        #expect(ninguna == nil)
    }
}

#if !os(Windows)
/// Las copias del núcleo (las mismas en el Mac y en Windows), contra un servidor en memoria y una carpeta temporal.
@Suite struct TransferRunTests {
    /// Lo que se ha contado (desde varias tareas).
    final class Contado: @unchecked Sendable {
        private let lock = NSLock()
        private var s = TransferStatus()
        var status: TransferStatus { lock.withLock { s } }
        var report: TransferReport {
            TransferReport(planned: { n in self.lock.withLock { self.s.total = n } },
                           copied: { n in self.lock.withLock { self.s.done = max(self.s.done, n) } },
                           fileDone: { n, v in self.lock.withLock { self.s.finishedFile(upTo: n, verified: v) } })
        }
    }

    func carpeta() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("netdeck-copias-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Bajar sin pisar lo que ya hay («a 2.cfg») y sin lo que no tiene nombre local; MD5 comprobado y bytes contados.
    @Test func bajarSinPisar() async throws {
        let fs = MemoryFileSystem()
        fs.files = ["/srv/a.cfg": Data("hola".utf8), "/srv/b.bin": Data(repeating: 7, count: 100_000)]
        let dir = try carpeta()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data("viejo".utf8).write(to: dir.appendingPathComponent("a.cfg"))
        let entries = [RemoteEntry(name: "a.cfg", path: "/srv/a.cfg", kind: .file, size: 4),
                       RemoteEntry(name: "b.bin", path: "/srv/b.bin", kind: .file)]       // (sin tamaño: por SIZE)
        let c = Contado()
        try await TransferRun.download(entries, from: fs, to: dir, verify: true, report: c.report)
        #expect(try String(contentsOf: dir.appendingPathComponent("a 2.cfg"), encoding: .utf8) == "hola")
        #expect(try String(contentsOf: dir.appendingPathComponent("a.cfg"), encoding: .utf8) == "viejo")
        #expect(try Data(contentsOf: dir.appendingPathComponent("b.bin")).count == 100_000)
        #expect(c.status.total == 100_004 && c.status.done == 100_004)
        #expect(c.status.files == 2 && c.status.verified == 2)

        let otra = Contado()
        try await TransferRun.download(entries, from: fs, to: dir, verify: false, localName: { $0 == "b.bin" ? nil : $0 },
                                       report: otra.report)
        #expect(otra.status.files == 1 && otra.status.verified == 0)
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("a 3.cfg").path))
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("b 2.bin").path))
    }

    /// Subir una carpeta entera (con su subcarpeta) y pasar de un servidor a otro en memoria.
    @Test func subirCarpetaYEntreServidores() async throws {
        let dir = try carpeta()
        defer { try? FileManager.default.removeItem(at: dir) }
        let raiz = dir.appendingPathComponent("conf")
        try FileManager.default.createDirectory(at: raiz.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try Data("uno".utf8).write(to: raiz.appendingPathComponent("uno.cfg"))
        try Data("dos!".utf8).write(to: raiz.appendingPathComponent("sub/dos.cfg"))
        let plan = try TransferRun.localPlan([raiz])            // (desde /var/…, que el recorrido da como /private/var/…)
        #expect(Set(plan.map(\.relative)) == ["conf", "conf/uno.cfg", "conf/sub", "conf/sub/dos.cfg"])

        let dst = MemoryFileSystem()
        let c = Contado()
        let entre = Counter()
        var report = c.report
        report.between = { entre.add() }
        try await TransferRun.upload([raiz], to: dst, dir: "/srv", verify: true, report: report)
        #expect(dst.files["/srv/conf/uno.cfg"] == Data("uno".utf8))
        #expect(dst.files["/srv/conf/sub/dos.cfg"] == Data("dos!".utf8))
        #expect(c.status.files == 2 && c.status.done == 7 && c.status.total == 7 && entre.count == 2)

        let otro = MemoryFileSystem()
        let puente = Contado()
        try await TransferRun.bridge([RemoteEntry(name: "uno.cfg", path: "/srv/conf/uno.cfg", kind: .file, size: 3)],
                                     from: dst, to: otro, dir: "/copia", verify: true, report: puente.report)
        #expect(otro.files["/copia/uno.cfg"] == Data("uno".utf8))
        #expect(puente.status.files == 1 && puente.status.verified == 1)
    }

    @Test func nombreLibre() throws {
        let dir = try carpeta()
        defer { try? FileManager.default.removeItem(at: dir) }
        let u = dir.appendingPathComponent("LEEME")
        #expect(TransferRun.freeName(u) == u)
        try Data().write(to: u)
        #expect(TransferRun.freeName(u).lastPathComponent == "LEEME 2")
    }
}
#endif
