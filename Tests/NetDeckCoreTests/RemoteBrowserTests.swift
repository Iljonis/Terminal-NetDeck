import Foundation
import Testing
@testable import NetDeckCore

#if !os(Windows)   // (va contra el sftp-server del Mac, con un guion de /bin/sh y SIGPIPE)
/// El explorador común a las dos apps contra un sftp-server de verdad (el del Mac, sin ssh ni red): lo que pregunta,
/// cuándo pisa y cuándo no, y «Editar» sin perder nunca la copia local.
@MainActor
@Suite(.serialized, .enabled(if: FileManager.default.isExecutableFile(atPath: "/usr/libexec/sftp-server")))
struct RemoteBrowserTests {
    final class Ventana: RemoteBrowserHost {
        var status = ""
        let sessions = SessionManager()
        let store: CredentialStore = MemoryCredentialStore()
        let policy = CredentialPolicy()
        let ledger = CredentialLedger()
        let transfers = TransferCenter()
        let sessionAutoPassword = false
        var credentialsRenaming = false
        let carpeta: URL
        /// ssh dice por qué se ha cortado en cuanto aparece «cortar» al lado de la carpeta.
        var seCorta = false
        /// Se cancela la contraseña: el askpass lo apunta en esta sesión y cierra ssh, que no dice nada.
        var cancelada: UUID?
        /// Lo que se contesta a cada pregunta (sin nada, «Cancelar») y lo preguntado.
        var respuestas: [(button: Int, text: String)] = []
        var preguntas: [RemoteQuestion] = []
        var abiertos: [URL] = []

        init(_ carpeta: URL) { self.carpeta = carpeta }
        func credentialsChanged() {}
        func sftpLaunch(_ route: ConnectionRoute) throws -> SFTPLaunch? {
            if let cancelada {
                return SFTPLaunch(executable: "/bin/sh", arguments: ["-c", "kill -TERM $$"], environment: [:], askpass: cancelada)
            }
            guard !seCorta else {
                let guion = #"exec 3<&0; /usr/libexec/sftp-server -d "$1" <&3 & while [ ! -e "$1-cortar" ]; do sleep 0.05; done; "#
                    + #"echo "Connection to 192.0.2.30 closed by remote host." >&2; kill $!"#
                return SFTPLaunch(executable: "/bin/sh", arguments: ["-c", guion, "sh", carpeta.path], environment: [:], askpass: nil)
            }
            return SFTPLaunch(executable: "/usr/libexec/sftp-server", arguments: ["-d", carpeta.path], environment: [:], askpass: nil)
        }
        func ask(_ q: RemoteQuestion, from browser: RemoteBrowser) async -> (button: Int, text: String) {
            preguntas.append(q)
            return respuestas.isEmpty ? (q.buttons.count - 1, "") : respuestas.removeFirst()
        }
        func openInEditor(_ file: URL, failed: @escaping @MainActor @Sendable (String) -> Void) { abiertos.append(file) }
        func refreshBrowsers(showing dirs: Set<String>, of fs: any RemoteFileSystem, except: RemoteBrowser?) {}
    }

    private func esperar(_ que: String, _ listo: () -> Bool) async throws {
        for _ in 0..<800 where !listo() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(listo(), "\(que)")
    }

    /// Una carpeta con «core-01.cfg» y «otra», y su explorador ya conectado.
    private func conectado(seCorta: Bool = false) async throws -> (RemoteBrowser, Ventana, URL) {
        let dir = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent("netdeck-explorador-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("otra"), withIntermediateDirectories: true)
        try "hostname core-01\n".write(to: dir.appendingPathComponent("core-01.cfg"), atomically: true, encoding: .utf8)
        let ventana = Ventana(dir)
        ventana.seCorta = seCorta
        let b = RemoteBrowser(route: ConnectionRoute(title: "ficheros-01", target: Endpoint(user: "tu.usuario", host: "192.0.2.30"), transport: .sftp), host: ventana)
        b.connect()
        try await esperar("conectar") { b.state == .connected && !b.entries.isEmpty }
        return (b, ventana, dir)
    }

    private func texto(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }

    @Test func carpetaNuevaRenombrarYMover() async throws {
        let (b, v, dir) = try await conectado()
        defer { b.shutdown(); try? FileManager.default.removeItem(at: dir) }
        v.respuestas = [(0, " nueva "), (0, "core-02.cfg"), (0, b.path + "/otra")]
        b.askNewFolder()
        try await esperar("carpeta") { b.entries.contains { $0.name == "nueva" } }
        b.askRename(try #require(b.entries.first { $0.name == "core-01.cfg" }))
        try await esperar("renombrar") { b.entries.contains { $0.name == "core-02.cfg" } }
        b.askMove(b.entries.filter { $0.name == "core-02.cfg" })
        try await esperar("mover") { FileManager.default.fileExists(atPath: dir.appendingPathComponent("otra/core-02.cfg").path) }
        #expect(v.preguntas.map(\.destructive) == [nil, nil, nil])
        #expect(v.preguntas.map { $0.field?.value } == ["", "core-01.cfg", b.path])
    }

    @Test func borrarPreguntaUnaVezYCancelarNoBorra() async throws {
        let (b, v, dir) = try await conectado()
        defer { b.shutdown(); try? FileManager.default.removeItem(at: dir) }
        b.askDelete(b.entries)
        b.askDelete(b.entries)                       // (dos clics seguidos)
        try await esperar("pregunta") { !v.preguntas.isEmpty && !b.asking }
        #expect(v.preguntas.count == 1 && v.preguntas[0].destructive == 0)
        #expect(texto(dir.appendingPathComponent("core-01.cfg")) != nil)
        v.respuestas = [(0, "")]
        b.askDelete(b.entries.filter { $0.name == "core-01.cfg" })
        try await esperar("borrar") { !b.entries.contains { $0.name == "core-01.cfg" } }
    }

    @Test func subirLoQueYaExistePregunta() async throws {
        let (b, v, dir) = try await conectado()
        let local = dir.appendingPathComponent("otra/core-01.cfg")
        defer { b.shutdown(); try? FileManager.default.removeItem(at: dir) }
        try "nuevo".write(to: local, atomically: true, encoding: .utf8)
        b.upload([local])
        try await esperar("pregunta") { v.preguntas.count == 1 }
        #expect(v.transfers.jobs.isEmpty)
        v.respuestas = [(0, "")]
        b.upload([local])
        try await esperar("subida") { v.transfers.jobs.first?.state == .done }
        #expect(texto(dir.appendingPathComponent("core-01.cfg")) == "nuevo")
    }

    /// Lo que ya hay se mira en el destino: la lista a la vista puede ser de antes.
    @Test func subirYCopiarMiranElDestinoYNoLaListaALaVista() async throws {
        let (b, v, dir) = try await conectado()
        let (otro, _, destino) = try await conectado()
        defer {
            b.shutdown(); otro.shutdown()
            try? FileManager.default.removeItem(at: dir); try? FileManager.default.removeItem(at: destino)
        }
        for carpeta in [dir, destino] {
            try "de otra persona".write(to: carpeta.appendingPathComponent("nuevo.cfg"), atomically: true, encoding: .utf8)
        }
        let local = dir.appendingPathComponent("otra/nuevo.cfg")
        try "mío".write(to: local, atomically: true, encoding: .utf8)
        #expect(!b.entries.contains { $0.name == "nuevo.cfg" } && !otro.entries.contains { $0.name == "nuevo.cfg" })
        b.upload([local])
        try await esperar("pregunta al subir") { v.preguntas.count == 1 }
        b.open(b.path + "/otra")
        try await esperar("abrir") { b.entries.contains { $0.name == "nuevo.cfg" } }
        b.send(b.entries, to: otro)
        try await esperar("pregunta al copiar") { v.preguntas.count == 2 }
        #expect(v.transfers.jobs.isEmpty)
    }

    /// Una copia en marcha refresca cada poco: ni devuelve a la carpeta de antes ni deshace lo que se elige mientras tanto.
    @Test func refrescarNoDeshaceLoQueSeHaceMientras() async throws {
        let (b, _, dir) = try await conectado()
        defer { b.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let otra = b.path + "/otra", cfg = b.path + "/core-01.cfg"
        b.selection = [cfg]
        b.refresh(note: "leído")
        b.selection = [otra]
        try await esperar("refrescar") { b.message == "leído" }
        #expect(b.selection == [otra])
        b.open(otra)
        b.refresh()
        try await esperar("entrar en la carpeta") { b.path == otra }
        b.refresh(note: "leída")                                // (sale cuando ya no queda ninguna lectura de las de antes)
        try await esperar("refrescar otra vez") { b.message == "leída" }
        #expect(b.path == otra && b.selection.isEmpty)
    }

    /// Lo que dice ssh al cortarse no siempre es lo mismo: cuenta que se ha cortado, no el texto.
    @Test func unaConexionCortadaDejaDeDarsePorConectada() async throws {
        signal(SIGPIPE, SIG_IGN)                                // (como la app al arrancar)
        let (b, _, dir) = try await conectado(seCorta: true)
        let cortar = URL(fileURLWithPath: dir.path + "-cortar")
        defer { b.shutdown(); for u in [dir, cortar] { try? FileManager.default.removeItem(at: u) } }
        try Data().write(to: cortar)
        try await Task.sleep(for: .milliseconds(600))           // (que llegue lo que dice ssh)
        for _ in 0..<100 where b.state == .connected {
            b.refresh()
            try await Task.sleep(for: .milliseconds(50))
        }
        guard case .failed = b.state else { Issue.record("\(b.state) \(b.message ?? "")"); return }
    }

    /// Cerrar la pestaña mientras lista corta ssh desde otro hilo, quizá a mitad de una escritura: da un error, no tira la app.
    @Test func cortarAMitadDeUnaEscrituraNoTiraLaApp() async throws {
        signal(SIGPIPE, SIG_IGN)                                // (como la app al arrancar)
        for _ in 0..<200 {
            let p = try ChildProcess(executable: "/bin/cat", arguments: [], environment: [:])
            let escribe = Task.detached { while (try? p.write(Data([0]))) != nil {} }
            try await Task.sleep(for: .microseconds(Int.random(in: 0...300)))
            p.terminate()
            await escribe.value
            #expect(throws: RemoteError.self) { try p.write(Data([0])) }
        }
    }

    @Test func copiarAOtroConChoqueMantieneLosDosOSeCancela() async throws {
        let (b, v, dir) = try await conectado()
        let (otro, _, destino) = try await conectado()
        defer {
            b.shutdown(); otro.shutdown()
            try? FileManager.default.removeItem(at: dir); try? FileManager.default.removeItem(at: destino)
        }
        let cfg = b.entries.filter { $0.name == "core-01.cfg" }
        b.send(cfg, to: otro)
        try await esperar("aviso de la misma carpeta o pregunta") { v.preguntas.count == 1 }
        #expect(v.preguntas[0].buttons.count == 4 && v.transfers.jobs.isEmpty)
        v.respuestas = [(1, "")]
        b.send(cfg, to: otro)
        try await esperar("copia") { v.transfers.jobs.first?.state == .done }
        #expect(FileManager.default.fileExists(atPath: destino.appendingPathComponent("core-01 2.cfg").path))
    }

    /// Guardar en el editor sube; si el servidor ha cambiado entretanto, se pregunta y cancelar no toca nada.
    @Test func editarSubeAlGuardarYPreguntaSiHaCambiado() async throws {
        let (b, v, dir) = try await conectado()
        let remoto = dir.appendingPathComponent("core-01.cfg")
        defer { b.shutdown(); try? FileManager.default.removeItem(at: dir) }
        let edits = try #require(b.edits)
        edits.edit(try #require(b.entries.first { $0.name == "core-01.cfg" }))
        try await esperar("abrir") { v.abiertos.count == 1 }
        let copia = v.abiertos[0]
        try "hostname core-01-editado\n".write(to: copia, atomically: true, encoding: .utf8)
        try await esperar("subir") { texto(remoto) == "hostname core-01-editado\n" }
        #expect(v.preguntas.isEmpty)
        try await esperar("dar por subido") { v.status.hasPrefix("✓") }

        try "de otra persona\n".write(to: remoto, atomically: true, encoding: .utf8)
        try "mi segundo cambio\n".write(to: copia, atomically: true, encoding: .utf8)
        try await esperar("conflicto") { v.preguntas.count == 1 }
        #expect(v.preguntas[0].buttons.count == 3 && v.preguntas[0].destructive == 0)
        #expect(texto(remoto) == "de otra persona\n" && texto(copia) == "mi segundo cambio\n")

        v.respuestas = [(1, "")]
        try "mi tercer cambio\n".write(to: copia, atomically: true, encoding: .utf8)
        try await esperar("copia al lado") { (try? FileManager.default.contentsOfDirectory(atPath: dir.path).count) == 3 }
        #expect(texto(remoto) == "de otra persona\n")
        b.shutdown()
        #expect(texto(copia) == "mi tercer cambio\n")          // (el editor sigue abierto: su copia no se borra)
        try? FileManager.default.removeItem(at: copia.deletingLastPathComponent())
    }

    @Test func cancelarLaConexionNoLaDejaColgada() async throws {
        let ventana = Ventana(FileManager.default.temporaryDirectory)
        let b = RemoteBrowser(route: ConnectionRoute(title: "ficheros-01", target: Endpoint(user: "tu.usuario", host: "192.0.2.30"), transport: .sftp), host: ventana)
        b.connect()
        b.cancelConnect()
        guard case .failed = b.state else { Issue.record("\(b.state)"); return }
        try await Task.sleep(for: .milliseconds(200))
        guard case .failed = b.state else { Issue.record("\(b.state)"); return }
    }

    @Test func cancelarLaContrasenaLoDice() async throws {
        let ventana = Ventana(FileManager.default.temporaryDirectory), sesion = UUID()
        try SafeFile.write(Askpass.encodeCancelled(host: "192.0.2.30") + "\n",
                           to: AppPaths.ensure(AppPaths.sessions).appendingPathComponent(sesion.uuidString))
        ventana.cancelada = sesion
        let b = RemoteBrowser(route: ConnectionRoute(title: "ficheros-01", target: Endpoint(user: "tu.usuario", host: "192.0.2.30"), transport: .sftp), host: ventana)
        b.connect()
        try await esperar("que falle") { b.state != .connecting }
        #expect(b.state == .failed(L("Conexión cancelada")))
        #expect(Askpass.takeAttempts(session: sesion).isEmpty)
    }

    /// El panel junto al terminal: espera a que entre, y ocultarlo no corta la conexión (cerrar la pestaña, sí).
    @Test func elPanelLateralEsperaAlTerminalYOcultarNoCorta() async throws {
        let ventana = Ventana(FileManager.default.temporaryDirectory)
        let terminal = ConnectionRoute(title: "core-01", target: Endpoint(user: "tu.usuario", host: "192.0.2.10"), transport: .ssh)
        let panel = SFTPSidePanel(key: "core-01", layout: SFTPPanelLayout(visible: false, width: 420), host: ventana)
        panel.show(for: terminal, now: false)
        let b = try #require(panel.browser)
        #expect(panel.waitingForLogin && b.state == .idle)
        panel.terminalLoggedIn(terminal)
        try await esperar("conectar") { b.state == .connected }
        panel.visible = false
        panel.show(for: terminal, now: true)
        #expect(panel.browser === b && b.state == .connected)
        panel.close()
        #expect(panel.browser == nil && b.state != .connected)
    }
}
#endif

@Suite struct RemoteSizeTests {
    @Test func lasRutasDeEsteEquipoComoEnSuSistema() {
        #expect(LocalFileSystem.shown("/C:/Datos/cfg", windows: true) == "C:\\Datos\\cfg")
        #expect(LocalFileSystem.shown("/", windows: true) == LocalFileSystem.thisComputer)
        #expect(LocalFileSystem.shown("/tmp/cfg", windows: false) == "/tmp/cfg")
    }

    @Test func unaRutaEscritaAMano() {
        for escrita in ["C:\\Datos\\cfg", "C:/Datos/cfg", "/C:/Datos/cfg", "C:\\Datos\\cfg\\"] {
            #expect(LocalFileSystem.typed(escrita, windows: true) == "/C:/Datos/cfg", "\(escrita)")
        }
        #expect(LocalFileSystem.typed("d:", windows: true) == "/d:" && LocalFileSystem.typed("/", windows: true) == "/")
        for mala in ["", "cfg", "C:cfg", "/Datos", "\\\\core-01\\cfg"] { #expect(LocalFileSystem.typed(mala, windows: true) == nil, "\(mala)") }
        // (en el Mac y en un servidor, como siempre: tal cual si empieza por «/»)
        #expect(LocalFileSystem.typed("/tmp/cfg", windows: false) == "/tmp/cfg" && LocalFileSystem.typed("C:\\cfg", windows: false) == nil)
    }

    @MainActor @Test func elPieEnSingularConUno() {
        let uno = RemoteEntry(name: "core-01.cfg", path: "/core-01.cfg", kind: .file, size: 17, modified: nil)
        #expect(RemoteBrowser.countText([uno]) == L("1 elemento · \(RemoteListing.size(17))"))
        #expect(RemoteBrowser.countText([uno, uno]) == L("\(2) elementos · \(RemoteListing.size(34))"))
        #expect([1, 2].map(RemoteBrowser.selectedText) == [L("1 elegido"), L("\(2) elegidos")])
    }

    @Test func comoElFinder() {
        #expect(RemoteListing.size(17) == ByteCountFormatter.string(fromByteCount: 17, countStyle: .file))
        #expect(RemoteListing.size(17).hasPrefix("17 "))
        #expect(RemoteListing.size(524_000).hasSuffix("KB"))
    }
}
