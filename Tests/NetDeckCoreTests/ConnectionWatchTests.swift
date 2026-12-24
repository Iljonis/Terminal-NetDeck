import Foundation
import Testing
@testable import NetDeckCore

/// Una pestaña de mentira: su pantalla (`FakeTerminal`), un proceso que sólo se apunta y las respuestas del usuario.
@MainActor final class PestanaFalsa: ConnectionHost {
    let id = UUID()
    var title = "core-01"
    var route: ConnectionRoute
    let gate = AutomationGate()
    let ledger = CredentialLedger()
    private(set) lazy var passwords = PasswordAutomation(store: MemoryCredentialStore([:]), ledger: ledger)
    var connection = 1
    var loggedIn = false
    var exited = false
    var place = TabPlace()
    var resyncs = 0
    var offersToSave = false
    var showsTerminal = true, anywayConfirmed = false, askedToSave = false
    private(set) var sucesos: [PasswordAutomation.Event] = [], escritas: [String] = []
    let io: FakeTerminal
    var responde: (ConnectionQuestion) -> Bool = { _ in true }
    var salto: ConnectionRoute?

    private(set) var dicho = "", preguntas: [ConnectionQuestion] = [], reconexiones = 0, cortes = 0
    private(set) lazy var watch = ConnectionWatch(self) { nil }

    init(_ route: ConnectionRoute, _ screen: [String] = [""]) {
        self.route = route
        io = FakeTerminal(screen)
        watch.launched()
    }

    func send(bytes: [UInt8]) { io.send(bytes: bytes) }
    var cursorRow: Int { io.cursorRow }
    var cursorLine: String { io.cursorLine }
    func lines(from row: Int) -> [String] { io.lines(from: row) }
    var revision: Int { io.revision }

    func say(_ text: String) { dicho += text }
    func cancelPasswordContext() { watch.cancelCommand() }
    func stopProcess() { cortes += 1 }
    func restart() { arranca(); reconexiones += 1 }
    func enter(_ hop: ConnectionRoute) { route = hop; arranca() }
    func typedHop() -> ConnectionRoute? { salto }
    func ask(_ question: ConnectionQuestion) async -> Bool { preguntas.append(question); return responde(question) }
    func passwordChanged(_ event: PasswordAutomation.Event) { sucesos.append(event) }
    func entered(with password: TypedPassword.Candidate) { escritas.append(password.secret) }

    private func arranca() {
        watch.restarting()
        connection += 1
        exited = false
        watch.launched()
    }

    /// ssh escribe `lineas` y, si se da un código, termina.
    func sale(_ lineas: [String], codigo: Int32? = nil) async {
        io.screen += lineas
        await watch.outputChanged()
        guard let codigo else { return }
        exited = true
        watch.ended(code: codigo)
        await watch.ending?.value
    }
}

@Suite @MainActor struct ConnectionWatchTests {
    static let directa = ConnectionRoute(title: "core-01", target: Endpoint(user: "tu.usuario", host: "core-01"))
    static let huella = "SHA256:" + String(repeating: "a", count: 43)

    static func avisoDeClave(_ archivo: String, huella: String = huella) -> [String] {
        ["@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@",
         "@    WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED!     @",
         "The fingerprint for the ED25519 key sent by the remote host is",
         "\(huella).",
         "Offending ED25519 key in \(archivo):3",
         "Host key for core-01 has changed and you have requested strict checking.",
         "Host key verification failed."]
    }

    static func pregunta(huella: String) -> [String] {
        ["ED25519 key fingerprint is \(huella).", "Are you sure you want to continue connecting (yes/no/[fingerprint])? "]
    }

    // MARK: - el salto a mano

    @Test func alSalirElPromptDelSaltoSeEscribeElSsh() async throws {
        var ruta = ConnectionRoute(title: "core-01 ⟵ bastion", target: Endpoint(host: "bastion"))
        ruta.thenCommand = "ssh tu.usuario@core-01"
        let p = PestanaFalsa(ruta, ["Password:"])
        try await Task.sleep(for: .milliseconds(400))
        #expect(p.io.sent.isEmpty && !p.watch.hopSent)               // (aún pide la contraseña del salto)
        p.io.screen.append("bastion# ")
        for _ in 0..<100 where p.io.sent.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        #expect(p.io.sent == ["ssh tu.usuario@core-01\r"])
        #expect(p.watch.hopSent && p.passwords.commandTarget?.host == "core-01")
    }

    @Test func escAntesDelPromptDelSaltoLoCorta() async throws {
        var ruta = ConnectionRoute(title: "core-01 ⟵ bastion", target: Endpoint(host: "bastion"))
        ruta.thenCommand = "ssh core-01"
        let p = PestanaFalsa(ruta)
        for _ in 0..<100 where !p.gate.isBusy { try await Task.sleep(for: .milliseconds(20)) }
        p.gate.abortAll()
        p.io.screen.append("bastion# ")
        try await Task.sleep(for: .milliseconds(600))
        #expect(p.io.sent.isEmpty)
    }

    // MARK: - el final

    @Test func alTerminarDiceElCodigoYComoSeguir() async {
        let p = PestanaFalsa(.local(shell: "/bin/zsh"))
        p.loggedIn = true
        await p.sale([], codigo: 0)
        #expect(p.dicho.contains(L(" (código \("0"))")) && p.dicho.contains("Esc"))
        #expect(p.preguntas.isEmpty)
    }

    /// Al cancelar la contraseña el askpass cierra ssh, que acaba sin código: ni se culpa a la guardada ni se pregunta nada.
    @Test func alCancelarLaContrasenaSoloDiceQueSeHaCerrado() async throws {
        var ruta = Self.directa
        ruta.jumpSpec = ["bastion"]
        let p = PestanaFalsa(ruta)
        try SafeFile.write(Askpass.encodeGiven(.named("AD"), host: "core-01") + "\n" + Askpass.encodeCancelled(host: "core-01") + "\n",
                           to: AppPaths.ensure(AppPaths.sessions).appendingPathComponent(p.id.uuidString))
        await p.sale(["tu.usuario@core-01's password:", "Permission denied, please try again.", "[NetDeck] cancelado"])
        p.exited = true
        p.watch.ended(code: nil)
        await p.watch.ending?.value
        #expect(p.dicho.contains(L("\r\n\u{1b}[38;5;204m[NetDeck] Sesión cerrada\("")\u{1b}[0m")) && !p.dicho.contains("«AD»"))
        #expect(p.preguntas.isEmpty && Askpass.takeAttempts(session: p.id).isEmpty)
    }

    @Test func laClaveCambiadaSeQuitaSoloSiSeAcepta() async throws {
        let archivo = FileManager.default.temporaryDirectory.appendingPathComponent("known_hosts-\(UUID().uuidString)")
        try Data("core-01 ssh-ed25519 AAAA\n".utf8).write(to: archivo)
        defer { try? FileManager.default.removeItem(at: archivo) }
        for acepta in [false, true] {
            let p = PestanaFalsa(Self.directa)
            var quitadas: [String] = []
            p.watch.context = { _ in .init(names: ["core-01"], files: [archivo]) }
            p.watch.remove = { host, _ in quitadas.append(host); return nil }
            p.responde = { _ in acepta }
            await p.sale(Self.avisoDeClave(archivo.path), codigo: 255)
            #expect(p.preguntas.count == 1 && p.preguntas[0].dangerous && p.preguntas[0].message.contains(Self.huella))
            #expect(quitadas == (acepta ? ["core-01"] : []) && p.reconexiones == (acepta ? 1 : 0))
            // (al reconectar, la pregunta de equipo nuevo se contesta sola: su huella es la aceptada)
            await p.sale(Self.pregunta(huella: Self.huella))
            #expect(p.io.sent == (acepta ? ["yes\r"] : []))
        }
    }

    @Test func conOtraHuellaAlReconectarContestaElUsuario() async throws {
        let archivo = FileManager.default.temporaryDirectory.appendingPathComponent("known_hosts-\(UUID().uuidString)")
        try Data("core-01 ssh-ed25519 AAAA\n".utf8).write(to: archivo)
        defer { try? FileManager.default.removeItem(at: archivo) }
        let p = PestanaFalsa(Self.directa)
        p.watch.context = { _ in .init(names: ["core-01"], files: [archivo]) }
        p.watch.remove = { _, _ in nil }
        await p.sale(Self.avisoDeClave(archivo.path), codigo: 255)
        await p.sale(Self.pregunta(huella: "SHA256:" + String(repeating: "b", count: 43)))
        #expect(p.reconexiones == 1 && p.io.sent.isEmpty)
    }

    /// Un aviso que habla de otro equipo (un banner, el salto) no toca nada ni llega a preguntar.
    @Test func elAvisoDeOtroEquipoNoTocaKnownHosts() async {
        let p = PestanaFalsa(Self.directa)
        p.watch.context = { _ in .init(names: ["edge-02"], files: []) }
        p.watch.remove = { _, _ in Issue.record("no se tenía que quitar nada"); return nil }
        await p.sale(Self.avisoDeClave("/tmp/known_hosts"), codigo: 255)
        #expect(p.preguntas.isEmpty && p.reconexiones == 0 && p.cortes == 1)
    }

    @Test func siElSaltoNoReenviaSePreguntaYSeEntraPorEl() async {
        var ruta = Self.directa, salto = ConnectionRoute(title: "core-01", target: Endpoint(host: "bastion"))
        ruta.jumps = [Endpoint(host: "bastion")]
        salto.thenCommand = "ssh core-01"
        for acepta in [false, true] {
            let p = PestanaFalsa(ruta)
            p.salto = salto
            p.responde = { _ in acepta }
            await p.sale(["channel 0: open failed: administratively prohibited: open failed", "stdio forwarding failed"], codigo: 255)
            #expect(p.preguntas.count == 1 && !p.preguntas[0].dangerous)
            #expect((p.route.thenCommand != nil) == acepta && p.passwords.onlySuggestDevices == acepta)
            // (una vez por pestaña: si no se ha querido, al reconectar no se vuelve a preguntar)
            if !acepta { await p.sale(["stdio forwarding failed"], codigo: 255); #expect(p.preguntas.count == 1) }
        }
    }

    /// Mientras se pregunta, el usuario ha reconectado: la respuesta es de la conexión de antes.
    @Test func laRespuestaDeUnaConexionAnteriorNoTocaLaDeAhora() async {
        var ruta = Self.directa
        ruta.jumps = [Endpoint(host: "bastion")]
        let p = PestanaFalsa(ruta)
        p.salto = Self.directa
        p.responde = { [unowned p] _ in p.connection += 1; return true }
        await p.sale(["stdio forwarding failed"], codigo: 255)
        #expect(p.preguntas.count == 1 && p.route.jumps.count == 1 && !p.passwords.onlySuggestDevices)
    }
}

@Suite @MainActor struct SeguimientoDePestanaTests {
    /// El nombre de la pestaña sigue al equipo en el que se está; el puesto a mano se queda hasta saltar a otro.
    @Test func elNombreSigueAlEquipo() {
        var ruta = ConnectionRoute(title: "core ⟵ bastion", target: Endpoint(user: "tu.usuario", host: "192.0.2.10"))
        var p = TabPlace()
        #expect(p.title(ruta) == "core")
        // (el hostname del propio destino no es otro equipo)
        #expect(p.follow("core-01#", arrived: true) && p.title(ruta) == "core" && p.path(ruta) == ruta.title)
        #expect(!p.follow("core-01(config)#", arrived: true) && !p.follow("sin prompt", arrived: true))
        p.rename(" Agregación ")
        #expect(p.title(ruta) == "Agregación")
        #expect(p.follow("pe-02>", arrived: true) && p.customTitle == nil && p.title(ruta) == "pe-02")
        #expect(p.path(ruta).contains("pe-02"))
        // (con el ssh escrito en el salto, el prompt del salto no es el destino)
        ruta.thenCommand = "ssh core-01"
        p = TabPlace()
        #expect(p.follow("bastion>", arrived: false) && p.title(ruta) == "bastion")
        #expect(p.follow("core-01#", arrived: true) && p.title(ruta) == "core" && p.path(ruta).contains("ssh core-01"))
    }

    /// Lo que va al equipo (tecleado o no) arma la contraseña del siguiente si es un ssh o un telnet, y la desarma si es
    /// otra orden. Antes del primer prompt, nada.
    @Test func soloUnSaltoArmaLaContrasena() async {
        let p = PestanaFalsa(ConnectionWatchTests.directa)
        p.watch.sending(Array("ssh tu.usuario@192.0.2.11\r".utf8))
        #expect(p.passwords.commandTarget == nil)
        await p.sale(["core-01#"])
        #expect(p.loggedIn && p.place.device == "core-01")
        p.watch.sending(Array("ssh tu.usuario@192.0.2.11\r".utf8))
        #expect(p.passwords.commandTarget?.host == "192.0.2.11")
        await p.sale(["core-01#"])
        p.watch.sending(Array("show version\r".utf8))
        #expect(p.passwords.commandTarget == nil)
        // (al recolocarse el búfer se suelta: lo de antes ya no se puede leer)
        await p.sale(["core-01#"])
        p.watch.sending(Array("ssh tu.usuario@192.0.2.11\r".utf8))
        p.resyncs += 1
        await p.sale(["core-01#"])
        #expect(p.passwords.commandTarget == nil)
    }

    /// La que escribe el usuario sólo se ofrece guardar si está encendido y sólo cuando ha entrado.
    @Test func laEscritaAManoSeOfreceAlEntrar() async {
        for encendido in [true, false] {
            let p = PestanaFalsa(ConnectionWatchTests.directa)
            p.offersToSave = encendido
            await p.sale(["tu.usuario@core-01's password: "])
            p.watch.typing(Array("ejemplo\r".utf8))
            #expect(p.escritas.isEmpty)
            await p.sale(["core-01#"])
            #expect(p.escritas == (encendido ? ["ejemplo"] : []))
        }
    }
}
