import Foundation
import Testing
@testable import NetDeckCore

/// Una ventana de mentira: sus pestañas, lo que pregunta y lo que se le pide.
@MainActor private final class VentanaFalsa: AutomationWindow {
    private(set) var tabs: [PestanaFalsa] = []
    var activa: PestanaFalsa?
    private(set) lazy var auto = TabAutomation(self)
    var excluidas: Set<UUID> = []

    var openTabs: [any ConnectionHost] { tabs }
    var activeTab: (any ConnectionHost)? { activa }
    var multiExecTabs: [any ConnectionHost] { tabs.filter { $0.route.acceptsMultiExec && !excluidas.contains($0.id) && !$0.exited } }
    var multiExecOn = false { didSet { auto.syncMultiExec() } }
    var status = "" { didSet { alCambiarEstado() } }
    var alCambiarEstado: () -> Void = {}

    var sessions = SessionManager()
    var buttons = ButtonFile()
    var macros = MacroLibrary()
    var store: CredentialStore = MemoryCredentialStore([:])
    let policy = CredentialPolicy(), ledger = CredentialLedger()
    var devicePasswordMode = PasswordAutomation.Mode.autoType

    var responde = true
    private(set) var preguntas: [(titulo: String, mensaje: String, peligrosa: Bool)] = []
    private(set) var avisosFuera = 0, rellenar: (boton: CommandButton, solo: UUID?)?, conectado: String?, enseñadas = 0
    private(set) var juntas: [UUID] = [], atascadas: [UUID] = []
    var alAbrir: (ConnectionRoute) -> PestanaFalsa? = { _ in nil }

    func mayHaveCredential(_ name: String) -> Bool { store.contains(.named(name)) }
    func isOpen(_ tab: any ConnectionHost) -> Bool { tabs.contains { $0 === tab } }
    func confirm(_ title: String, _ message: String, ok: String, dangerous: Bool) async -> Bool {
        preguntas.append((title, message, dangerous))
        return responde
    }
    func setNotice(_ event: PasswordAutomation.Event?, in tab: any ConnectionHost) { if event == nil { avisosFuera += 1 } }
    func activate(_ tab: any ConnectionHost) { activa = tab as? PestanaFalsa }
    func focus(_ tab: (any ConnectionHost)?) {}
    func openTab(_ route: ConnectionRoute) -> (any ConnectionHost)? {
        guard let p = alAbrir(route) else { return nil }
        tabs.append(p)
        return p
    }
    func connect(to text: String) { conectado = text }
    func fill(_ button: CommandButton, only: (any ConnectionHost)?) { rellenar = (button, only?.id) }
    func showMacroDraft() { enseñadas += 1 }
    func showTogether(_ tabs: [any ConnectionHost], stuck: [any ConnectionHost]) { (juntas, atascadas) = (tabs.map(\.id), stuck.map(\.id)) }

    /// Una pestaña ya dentro del equipo, en su prompt; a cada orden contesta otra vez con él.
    @discardableResult
    func pon(_ equipo: String, prompt: String? = nil) -> PestanaFalsa {
        let p = PestanaFalsa(ConnectionRoute(title: equipo, target: Endpoint(user: "tu.usuario", host: equipo)), [prompt ?? "\(equipo)#"])
        p.io.respond = { _ in ["\(equipo)#"] }
        p.loggedIn = true
        tabs.append(p)
        if activa == nil { activa = p }
        auto.syncMultiExec()
        return p
    }

    func quita(_ p: PestanaFalsa) { tabs.removeAll { $0 === p } }
}

@Suite @MainActor struct TabAutomationTests {
    private func espera(_ que: @MainActor () -> Bool) async {
        for _ in 0..<400 where !que() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    private func teclea(_ texto: String, en p: PestanaFalsa, _ v: VentanaFalsa) -> Bool {
        texto.utf8.reduce(false) { _, b in v.auto.typed([b], in: p) }
    }

    // MARK: - el teclado

    @Test func escCortaLoAutomaticoYCtrlCAdemasLlega() {
        let v = VentanaFalsa(), a = v.pon("core-01")
        let corte = a.gate.begin()
        #expect(v.auto.typed([27], in: a) && corte.isTripped && v.status.hasPrefix("⎋"))
        let otro = v.auto.sharedGate.begin()
        #expect(!v.auto.typed([3], in: a) && otro.isTripped)            // (a la pestaña, como siempre)
        #expect(!v.auto.typed([27], in: a))                              // (sin nada en marcha, Esc es del equipo)
    }

    @Test func mientrasSePegaLoTecleadoNoSeMezclaYEscLoCorta() async {
        let v = VentanaFalsa(), a = v.pon("core-01")
        a.io.respond = { _ in [] }                                       // (no contesta: el pegado se queda esperando)
        let pegado = Task { await v.auto.paste("show clock\nshow version", allowDangerous: false, toAll: false) }
        await espera { !a.io.sent.isEmpty }
        #expect(v.auto.typed(Array("x".utf8), in: a) && v.status.hasPrefix("⏳"))
        #expect(v.auto.moveBlocker(a) != nil)
        #expect(v.auto.typed([27], in: a))
        await pegado.value
        #expect(a.io.sent == ["show clock\r"] && v.auto.moveBlocker(a) == nil && !v.auto.typed(Array("x".utf8), in: a))
    }

    @Test func multiExecReparteSoloALosQueEstanDentro() {
        let v = VentanaFalsa(), a = v.pon("core-01"), b = v.pon("core-02"), c = v.pon("core-03"), d = v.pon("core-04")
        c.loggedIn = false
        v.excluidas = [d.id]
        v.multiExecOn = true
        #expect(teclea("sh", en: a, v))
        #expect(a.io.sent == ["s", "h"] && b.io.sent == ["s", "h"] && c.io.sent.isEmpty && d.io.sent.isEmpty)
        #expect(!teclea("x", en: d, v))                                  // (la excluida escribe sólo en ella)
    }

    @Test(arguments: [false, true]) func unIntroPeligrosoEnVariasSePregunta(acepta: Bool) async {
        let v = VentanaFalsa(), a = v.pon("core-01"), b = v.pon("core-02")
        v.responde = acepta
        v.multiExecOn = true
        _ = teclea("reload", en: a, v)
        #expect(v.auto.typed([13], in: a) && v.auto.confirmingEnter == a.id)
        await espera { v.auto.confirmingEnter == nil }
        #expect(v.preguntas.count == 1 && v.preguntas[0].peligrosa && v.preguntas[0].titulo.contains("reload"))
        #expect(b.io.sent.last == (acepta ? "\r" : "d"))
        #expect(v.status.hasPrefix("⎋") == !acepta)
    }

    @Test func alConfirmarConLaPestanaCerradaNoSeEnviaANadie() async {
        let v = VentanaFalsa(), a = v.pon("core-01"), b = v.pon("core-02")
        v.multiExecOn = true
        _ = teclea("reload", en: a, v)
        _ = v.auto.typed([13], in: a)
        v.quita(a)
        await espera { v.auto.confirmingEnter == nil }
        #expect(b.io.sent.last == "d")
    }

    @Test func suTeclaFUsaElBotonEnElPanelDondeSePulsa() {
        let v = VentanaFalsa(), a = v.pon("core-01"), b = v.pon("core-02")
        v.buttons.buttons = [CommandButton(group: "g", mode: .run, name: "Reloj", command: "show clock", hotkey: "F5")]
        #expect(v.activa === a && v.auto.typed(Array("\u{1b}[15~".utf8), in: b))
        #expect(v.activa === b && b.io.sent == ["show clock\r"] && a.io.sent.isEmpty && v.status == "▶ Reloj")
    }

    // MARK: - macros

    @Test func seGrabaLoTecleadoYSeEnsena() {
        let v = VentanaFalsa(), a = v.pon("core-01")
        v.auto.toggleRecording()
        #expect(v.auto.recording == a.id && v.auto.moveBlocker(a) != nil)
        for b in Array("show clock\r".utf8) { if !v.auto.typed([b], in: a) { a.send(bytes: [b]) } }
        v.auto.toggleRecording()
        #expect(v.auto.recording == nil && v.enseñadas == 1)
        #expect(v.auto.macroDraft?.lines == ["show clock"])
    }

    @Test func enLaVistaGraficaNoSeGrabaNiSePegaNada() async {
        let v = VentanaFalsa(), a = v.pon("core-01")
        a.showsTerminal = false
        v.auto.toggleRecording()
        #expect(v.auto.recording == nil && v.status.hasPrefix("✗"))
        await v.auto.paste("show clock", allowDangerous: false, toAll: false)
        #expect(a.io.sent.isEmpty && v.status.hasPrefix("✗"))
    }

    @Test func laMacroPreguntaYLuegoAvisaDeLasPeligrosas() async {
        let v = VentanaFalsa(), a = v.pon("core-01")
        let m = Macro(name: "m", confirm: true, steps: Macro.recorded(["reload"]))
        await v.auto.run(m, toAll: false)
        #expect(v.preguntas.map(\.peligrosa) == [false, true] && v.preguntas[1].mensaje.contains("reload"))
        #expect(a.io.sent == ["reload\r"] && !v.auto.macroRunning && v.status.contains("✓ 1/1"))
        v.responde = false
        await v.auto.run(Macro(name: "m", steps: Macro.recorded(["reload"])), toAll: false)
        #expect(a.io.sent.count == 1 && v.status.hasPrefix("⎋"))
    }

    @Test func laMacroVaATodasLasDeMultiExec() async {
        let v = VentanaFalsa(), a = v.pon("core-01"), b = v.pon("core-02")
        v.multiExecOn = true
        await v.auto.run(Macro(name: "m", steps: Macro.recorded(["show clock"])), toAll: true)
        #expect(a.io.sent == ["show clock\r"] && b.io.sent == ["show clock\r"])
        #expect(v.status.contains("✓ 1/1") && !v.status.hasPrefix("✗"))
    }

    @Test func enLaPestanaQueSeGrabaNoSeReproduce() async {
        let v = VentanaFalsa(), a = v.pon("core-01")
        v.auto.toggleRecording()
        await v.auto.run(Macro(name: "m", steps: Macro.recorded(["show clock"])), toAll: false)
        #expect(a.io.sent.isEmpty && v.status.hasPrefix("✗"))
    }

    // MARK: - botones

    @Test func conHuecosPrimeroSeRellenan() {
        let v = VentanaFalsa(), a = v.pon("core-01")
        let b = CommandButton(group: "g", mode: .run, name: "Ping", command: "ping {{ip}}")
        v.auto.run(b)
        #expect(v.rellenar?.boton == b && v.rellenar?.solo == nil && a.io.sent.isEmpty)
        v.auto.run(b, only: a)                       // (desde su propia ventana: al rellenarlo, sólo a ella)
        #expect(v.rellenar?.solo == a.id && a.io.sent.isEmpty)
        v.auto.run(b, values: ["ip": "192.0.2.1"])
        #expect(a.io.sent == ["ping 192.0.2.1\r"])
    }

    @Test(arguments: [false, true]) func unBotonPeligrosoSePregunta(acepta: Bool) async {
        let v = VentanaFalsa(), a = v.pon("core-01")
        v.responde = acepta
        v.auto.run(CommandButton(group: "g", mode: .run, name: "Fuera", command: "reload"))
        #expect(a.io.sent.isEmpty)
        await espera { !v.status.isEmpty }
        #expect(v.preguntas.count == 1 && a.io.sent == (acepta ? ["reload\r"] : []))
        #expect(v.status.hasPrefix(acepta ? "▶" : "⎋"))
    }

    /// Una orden nunca va a una petición de contraseña: iría como contraseña.
    @Test func dondePidenContrasenaNoSeEscribeUnaOrden() {
        let v = VentanaFalsa(), a = v.pon("core-01", prompt: "Password:")
        v.auto.run(CommandButton(group: "g", mode: .run, name: "Reloj", command: "show clock"))
        #expect(a.io.sent.isEmpty && v.status.hasPrefix("✗"))
    }

    @Test func variasOrdenesVanUnaAUna() async {
        let v = VentanaFalsa(), a = v.pon("core-01")
        v.auto.run(CommandButton(group: "g", mode: .run, name: "Dos", command: "show clock ;; show version"))
        await espera { a.io.sent.count == 2 }
        #expect(a.io.sent == ["show clock\r", "show version\r"])
    }

    @Test func soloEnSuPestanaSiEstaEnOtraVentana() {
        let v = VentanaFalsa(), a = v.pon("core-01"), suelta = PestanaFalsa(a.route, ["core-09#"])
        suelta.loggedIn = true
        v.multiExecOn = true
        v.buttons.buttons = [CommandButton(group: "g", mode: .run, name: "Reloj", command: "show clock", hotkey: "F5")]
        #expect(v.auto.typed(Array("\u{1b}[15~".utf8), in: suelta))
        #expect(suelta.io.sent == ["show clock\r"] && a.io.sent.isEmpty && v.activa === a)
    }

    /// Varias órdenes van por el pegado seguro: también sólo a la suya, con o sin MultiExec.
    @Test(arguments: [false, true]) func variasOrdenesSoloEnSuPestana(multi: Bool) async {
        let v = VentanaFalsa(), a = v.pon("core-01"), suelta = PestanaFalsa(a.route, ["core-09#"])
        suelta.loggedIn = true
        suelta.io.respond = { _ in ["core-09#"] }
        v.multiExecOn = multi
        v.buttons.buttons = [CommandButton(group: "g", mode: .run, name: "Dos", command: "show clock ;; show version", hotkey: "F5")]
        #expect(v.auto.typed(Array("\u{1b}[15~".utf8), in: suelta))
        await espera { suelta.io.sent.count == 2 }
        #expect(suelta.io.sent.map(\.trimmed) == ["show clock", "show version"] && a.io.sent.isEmpty)
    }

    @Test func elBotonDeSesionConectaYElDeContrasenaLaEscribe() async {
        let v = VentanaFalsa()
        v.auto.run(CommandButton(group: "g", mode: .session, name: "S", command: "core-01"))
        #expect(v.conectado == "core-01")
        let a = v.pon("core-01", prompt: "Password:")
        a.io.respond = { _ in [] }
        v.auto.run(CommandButton(group: "g", mode: .pass, name: "P", command: "no-está"))
        #expect(v.status.hasPrefix("🔑") && a.io.sent.isEmpty)
        v.auto.run(CommandButton(group: "g", mode: .clave, name: "C", command: "ejemplo"))
        await espera { v.avisosFuera == 1 }
        #expect(a.io.sent == ["ejemplo\r"])
    }

    @Test func elLoginNoEscribeEnLaPeticionDeOtroUsuario() {
        let v = VentanaFalsa()
        v.store = MemoryCredentialStore([.named("AD"): "ejemplo"])
        let a = v.pon("core-01", prompt: "otro@core-01's password:")
        v.auto.run(CommandButton(group: "g", mode: .login, name: "L", command: "tu.usuario / AD"))
        #expect(v.status.contains("otro") && v.status.hasPrefix("✗") && a.io.sent.isEmpty)
    }

    // MARK: - pegar

    @Test func seVuelveAPreguntarSiCambiaACuantasVa() throws {
        let v = VentanaFalsa(), a = v.pon("core-01")
        v.pon("core-02")
        #expect(v.auto.review("show clock", in: a, enabled: true, threshold: 3) == nil)
        var p = try #require(v.auto.review("reload", in: a, enabled: true, threshold: 3))
        #expect(p.tabs == 1 && v.auto.accepts(&p, in: a))
        v.multiExecOn = true
        #expect(!v.auto.accepts(&p, in: a) && p.tabs == 2 && p.moved && v.auto.accepts(&p, in: a))
        a.io.screen = ["Password:"]                                       // (lo pegado sería la contraseña: no se enseña)
        #expect(v.auto.review("reload", in: a, enabled: true, threshold: 3) == nil)
    }

    // MARK: - contraseñas

    @Test func sinEsperarSePreguntaUnaVezPorPestana() async {
        let v = VentanaFalsa(), a = v.pon("core-01")
        let ref = CredentialRef.named("AD")
        v.store = MemoryCredentialStore([ref: "ejemplo"])
        v.auto.typePasswordAnyway(ref, in: a, pressReturn: false)
        await espera { v.preguntas.count == 1 && !v.status.isEmpty }
        v.auto.typePasswordAnyway(ref, in: a, pressReturn: false)
        await espera { v.preguntas.count > 1 || a.anywayConfirmed }
        #expect(v.preguntas.count == 1 && a.anywayConfirmed)
    }

    @Test func soloSeOfreceGuardarElLoginDeLaSesionYUnaVez() {
        let v = VentanaFalsa(), a = v.pon("core-01")
        func escrita(_ cuenta: String) -> TypedPassword.Candidate { .init(secret: "ejemplo", account: cuenta, row: 0, at: Date()) }
        #expect(TypedOffer(escrita("admin@core-09"), in: a) == nil)
        let o = TypedOffer(escrita("tu.usuario@core-01"), in: a)
        #expect(o?.name == "tu.usuario" && o?.account == "tu.usuario@core-01")
        #expect(TypedOffer(escrita("tu.usuario@core-01"), in: a) == nil)
    }

    /// (cuándo se asigna, en `CredentialCenterTests`)
    @Test func laGuardadaSeAsignaALaSesionTengaOtraONo() {
        let texto = "Host core-01\nHost core-02\n  # @clave otra\n"
        func claves(_ sesion: String, _ nombre: String = "AD") -> [String]? {
            SessionFile.assigning(nombre, to: sesion, in: texto).map { SessionFile(text: $0).sessions.map(\.credential) }
        }
        #expect(claves("core-01") == ["AD", "otra"])
        #expect(claves("core-02") == ["", "AD"])
        #expect(claves("no-está") == nil)
        #expect(claves("core-01", "AD\n  ProxyCommand x") == nil && claves("core-01", "A\u{1b}D") == nil)
    }

    // MARK: - listas

    @Test func lasDeUnaListaQuedanJuntasYLasAtascadasFueraDeMultiExec() async {
        let v = VentanaFalsa(), ref = CredentialRef.named("AD")
        v.store = MemoryCredentialStore([ref: "ejemplo"])
        v.auto.listPace.spacing = .milliseconds(1)
        v.auto.listPace.poll = .milliseconds(1)
        v.auto.listPace.jumpTimeout = .milliseconds(200)
        v.auto.listPace.deviceTimeout = .milliseconds(200)
        v.auto.listPace.maxRetries = 0
        v.alAbrir = { ruta in
            let p = PestanaFalsa(ruta, ["tu.usuario@bastion:~$ "])
            p.loggedIn = true
            p.io.respond = { orden in
                if orden == "ssh tu.usuario@192.0.2.11" { return ["tu.usuario@192.0.2.11's password:"] }
                return orden == "ejemplo" ? ["core-11#"] : []              // (el .12 no contesta: se queda en el salto)
            }
            return p
        }
        let equipos = [Endpoint(host: "192.0.2.11"), Endpoint(host: "192.0.2.12")]
        var enElSalto: [Bool] = []
        v.alCambiarEstado = { [unowned v] in
            // (mientras sigue la lista, lo de MultiExec no llega a la que aún está en el prompt del salto)
            if let ultima = v.tabs.last, ultima.route.title == "192.0.2.12" { enElSalto.append(v.auto.multiExec.awaitingAuth(ultima)) }
        }
        await v.auto.run(JumpList(name: "lista", jump: "bastion", user: "tu.usuario", devices: equipos,
                                  credential: .init(ref: ref, owners: ["tu.usuario"], origin: .defaultCredential)))
        #expect(v.tabs.map(\.route.title) == ["192.0.2.11", "192.0.2.12"])
        #expect(v.juntas == v.tabs.map(\.id) && v.atascadas == [v.tabs[1].id])
        #expect(!enElSalto.isEmpty && enElSalto.allSatisfy { $0 } && !v.auto.multiExec.awaitingAuth(v.tabs[1]))
        #expect(v.tabs.allSatisfy { $0.passwords.mode == .autoType } && v.status.contains("1/2"))
    }
}
