import Foundation
import Testing
@testable import NetDeckCore

/// Dos sesiones con el mismo usuario y contraseñas distintas: guardar la de una no le cambia la suya a la otra sin preguntar,
/// y desde entonces cada una entra con la suya.
@Suite(.serialized) @MainActor struct ContrasenaPorSesionTests {
    nonisolated private static func dos(_ una: String, _ otra: String, antes: String = "") -> String {
        "\(antes)Host core-01\n  User root\n\(una)Host core-02\n  User root\n\(otra)"
    }
    /// Las dos eligen «root».
    nonisolated private static let conNombre = dos("  HostName 192.0.2.1\n  # @clave root\n", "  HostName 192.0.2.2\n  # @clave root\n")

    // MARK: - en la pestaña

    @Test(arguments: [
        conNombre,
        // la del grupo
        dos("  HostName 192.0.2.1\n", "  HostName 192.0.2.2\n", antes: "# @grupo Core\n# @clave-grupo root\n"),
        // «root@192.0.2.1»: un NAT con dos puertos, o la misma IP detrás de dos saltos
        dos("  HostName 192.0.2.1\n  Port 2201\n", "  HostName 192.0.2.1\n  Port 2202\n"),
        dos("  HostName 192.0.2.1\n  ProxyJump tu.usuario@198.51.100.1\n", "  HostName 192.0.2.1\n  ProxyJump tu.usuario@198.51.100.2\n")
    ])
    func cadaSesionSeQuedaConLaSuya(_ texto: String) throws {
        let casa = try Casa(texto, [.named("root"): "la-de-core-01", .device("root", "192.0.2.1"): "la-de-core-01"])
        defer { casa.borra() }
        let ui = try casa.entra(en: "core-02", clave: "la-de-core-02")
        #expect(ui.answers == ["la-de-core-01", "la-de-core-02"])
        #expect(ui.questions.count == 2 && ui.questions.last?.contains("core-01") == true)
        #expect(try casa.entra(en: "core-01", clave: "la-de-core-01").answers == ["la-de-core-01"])
        let otraVez = try casa.entra(en: "core-02", clave: "la-de-core-02")
        #expect(otraVez.answers == ["la-de-core-02"] && otraVez.questions.isEmpty)
        #expect(try casa.store.password(for: .named("root@core-02")) == "la-de-core-02")
        // (la suya ya no es la de nadie más: si cambia, una sola pregunta)
        #expect(try casa.entra(en: "core-02", clave: "otra").questions.count == 1)
    }

    /// Las que comparten «AD» a propósito: al caducar se cambia en todas de una vez.
    @Test func siSeDiceQueSiCambiaEnTodas() throws {
        let casa = try Casa(Self.conNombre, [.named("root"): "caducada"])
        defer { casa.borra() }
        try casa.entra(en: "core-02", clave: "nueva", enTodas: true)
        #expect(try casa.entra(en: "core-01", clave: "nueva").answers == ["nueva"])
        #expect(try casa.store.accounts(in: .named) == ["root"])
        #expect(try SessionFile(contentsOf: casa.file).sessions.map(\.credential) == ["root", "root"])
    }

    /// Un ssh y un sftp al mismo sitio, o la sesión de un salto escrito a mano en otra: es la misma contraseña.
    @Test func elMismoAccesoNoSePregunta() throws {
        let casa = try Casa(Self.dos("  HostName 192.0.2.1\n  ProxyJump root@198.51.100.1\n", "  HostName 192.0.2.1\n  ProxyJump root@198.51.100.1\n  # @tipo sftp\n",
                                     antes: "Host bastion\n  HostName 198.51.100.1\n  User root\n"),
                            [.device("root", "192.0.2.1"): "vieja", .device("root", "198.51.100.1"): "vieja"])
        defer { casa.borra() }
        #expect(try casa.entra(en: "core-02", clave: "nueva").questions.count == 1)
        #expect(try casa.entra(en: "core-01", clave: "nueva").answers == ["nueva"])
        #expect(try casa.entra(en: "core-01", clave: "nueva", equipo: "root@198.51.100.1").questions.count == 1)
        #expect(try casa.entra(en: "bastion", clave: "nueva").answers == ["nueva"])
    }

    /// La misma sesión en dos pestañas que preguntan a la vez: la segunda guarda en la que le ha dado la primera, si no la usa nadie más.
    @Test(arguments: ["", "Host core-03\n  HostName 192.0.2.3\n  # @clave root@core-02\n", "# @grupo Core\n# @clave-grupo root@core-02\nHost core-03\n  HostName 192.0.2.3\n"])
    func enDosPestanasALaVezNoSeRepite(_ otra: String) throws {
        let casa = try Casa(Self.conNombre, [.named("root"): "la-de-core-01"])
        defer { casa.borra() }
        let antes = try casa.sesiones()
        try casa.entra(en: "core-02", clave: "la primera")
        try (String(contentsOf: casa.file, encoding: .utf8) + otra).write(to: casa.file, atomically: true, encoding: .utf8)
        try casa.entra(en: "core-02", clave: "la segunda", antes: antes)
        let suya = otra.isEmpty ? "root@core-02" : "root@core-02-2"
        #expect(try casa.claves[1] == suya && casa.store.password(for: .named(suya)) == "la segunda")
        #expect(try casa.store.accounts(in: .named).count == (otra.isEmpty ? 2 : 3))
        #expect(try casa.store.password(for: .named("root")) == "la-de-core-01")
    }

    /// Ni en la que se le elija en el gestor mientras se pregunta: puede ser también de un botón, de una lista o de una sesión ajena.
    @Test func laElegidaMientrasSePreguntaNoSePisa() throws {
        let casa = try Casa(Self.conNombre, [.named("root"): "la-de-core-01", .named("AD"): "la-de-todos"])
        defer { casa.borra() }
        let antes = try casa.sesiones()
        try Self.dos("  HostName 192.0.2.1\n  # @clave root\n", "  HostName 192.0.2.2\n  # @clave AD\n")
            .write(to: casa.file, atomically: true, encoding: .utf8)
        try casa.entra(en: "core-02", clave: "la-de-core-02", antes: antes)
        #expect(try casa.store.password(for: .named("AD")) == "la-de-todos")
        #expect(try casa.claves[1] == "root@core-02" && casa.store.password(for: .named("root@core-02")) == "la-de-core-02")
    }

    /// Una de un ssh_config ajeno no puede tener la suya (en ese archivo no se escribe): con Intro no se guarda.
    @Test func unaSesionAjenaNoPisaLaDeLaApp() throws {
        let casa = try Casa("Host core-01\n  HostName 192.0.2.1\n  User root\n  Port 2201\n", [.device("root", "192.0.2.1"): "la-de-core-01"])
        defer { casa.borra() }
        let ajenas = "Host core-02\n  HostName 192.0.2.1\n  User root\n  Port 2202\n"
        let ui = try casa.entra(en: "core-02", clave: "la-de-core-02", ajenas: ajenas)
        #expect(ui.answers.last == "la-de-core-02" && ui.questions.count == 2 && ui.said.contains(L("\(Askpass.marker) no guardada\n")))
        #expect(try casa.store.password(for: .device("root", "192.0.2.1")) == "la-de-core-01")
        #expect(try casa.store.accounts(in: .named).isEmpty)
    }

    /// Ni al revés: en el archivo de la app sólo la usa ésta, pero también es la de una ajena.
    @Test func laDeLaAppNoPisaLaDeUnaAjena() throws {
        let casa = try Casa("Host core-02\n  HostName 192.0.2.2\n  User root\n  # @clave root\n", [.named("root"): "la-de-core-09"])
        defer { casa.borra() }
        try casa.entra(en: "core-02", clave: "la-de-core-02", ajenas: "Host core-09\n  HostName 192.0.2.9\n  User root\n  # @clave root\n")
        #expect(try casa.claves == ["root@core-02"] && casa.store.password(for: .named("root")) == "la-de-core-09")
    }

    /// El Administrador de credenciales de Windows no distingue mayúsculas: allí es la misma entrada, y se pregunta.
    @Test func conOtrasMayusculasEsLaMismaSoloEnWindows() throws {
        let una = CredentialRef.named("root@Router1"), otra = CredentialRef.named("root@router1"), win = LocalFileSystem.isWindows
        #expect(una.isSameEntry(as: otra, windows: true) && !una.isSameEntry(as: otra, windows: false))
        #expect(!una.isSameEntry(as: .device("root", "Router1"), windows: true))
        let casa = try Casa("Host core-01\n  HostName 192.0.2.1\n  # @clave root@Router1\nHost core-02\n  HostName 192.0.2.2\n", [:])
        defer { casa.borra() }
        let app = try casa.sesiones()
        #expect(app.others(using: otra, than: nil) == (win ? ["core-01"] : []) && app.uses(otra) == win)
        #expect(try SessionFile(contentsOf: casa.file).usage(ofNamed: otra.account).sessions.isEmpty == !win)
    }

    // MARK: - el archivo de sesiones

    /// Lo escrito a mano queda como estaba, byte a byte: sólo cambia su «# @clave», o se añade si no tenía (la del grupo).
    @Test(arguments: ["\n", "\r\n"]) func soloSeTocaSuLinea(_ fin: String) throws {
        func texto(_ dos: String, _ tres: String) -> String {
            """
            # Mis notas: no borrar
            Host core-01
              HostName 192.0.2.1
              User root
              Port 22
              IdentityFile ~/.ssh/uno
              IdentityFile ~/.ssh/dos
              IdentitiesOnly no
              # @clave root

            Host "core-02"
            \tUser=root
            \t# @clave \(dos)
            \tHostName 192.0.2.2
            Match host core-02
              # @clave root
              ServerAliveInterval 15
            # @grupo Otro
            # @clave-grupo root
            Host core-03\(tres)
              HostName 192.0.2.3
              User root
            """.replacingOccurrences(of: "\n", with: fin)
        }
        let casa = try Casa(texto("root", ""), [.named("root"): "la-de-core-01"])
        defer { casa.borra() }
        try casa.entra(en: "core-02", clave: "la-de-core-02")
        #expect(try Data(contentsOf: casa.file) == Data(texto("root@core-02", "").utf8))
        try casa.entra(en: "core-03", clave: "la-de-core-03")
        #expect(try Data(contentsOf: casa.file) == Data(texto("root@core-02", "\n    # @clave root@core-03").utf8))
        #expect(try casa.claves == ["root", "root@core-02", "root@core-03"])
    }

    /// Lo que guarda otra ventana a la vez no se pierde.
    @Test func laSesionNuevaDeOtraVentanaSigueAhi() throws {
        var casa = try Casa(Self.conNombre, [.named("root"): "la-de-core-01"])
        defer { casa.borra() }
        casa.alCrear = { [file = casa.file] in
            try (Self.conNombre + "Host core-09\n  HostName 192.0.2.9\n").write(to: file, atomically: true, encoding: .utf8)
        }
        try casa.entra(en: "core-02", clave: "la-de-core-02")
        #expect(try casa.claves == ["root", "root@core-02", ""])
    }

    /// Si no se le puede asignar (otra ventana acaba de borrar la sesión), no queda nada a medias y se entra igual.
    @Test func siNoSePuedeAsignarNoSeGuarda() throws {
        let sinElla = "Host core-01\n  HostName 192.0.2.1\n  User root\n  # @clave root\n"
        var casa = try Casa(Self.conNombre, [.named("root"): "la-de-core-01"])
        defer { casa.borra() }
        casa.alCrear = { [file = casa.file] in try sinElla.write(to: file, atomically: true, encoding: .utf8) }
        let ui = try casa.entra(en: "core-02", clave: "la-de-core-02")
        #expect(ui.answers.last == "la-de-core-02" && ui.said.contains(SharedPassword.failure("core-02")))
        #expect(try casa.store.accounts(in: .named) == ["root"] && String(contentsOf: casa.file, encoding: .utf8) == sinElla)
        #expect(try casa.store.password(for: .named("root")) == "la-de-core-01")
    }

    #if !os(Windows)   // (allí crear un enlace pide permisos)
    /// El archivo puede ser un enlace a otra carpeta: lo sigue siendo, y la app, abierta desde antes, se entera del cambio.
    @Test func siElArchivoEsUnEnlaceLoSigueSiendo() throws {
        let casa = try Casa(Self.conNombre, [.named("root"): "la-de-core-01"]), real = casa.dir.appendingPathComponent("real")
        defer { casa.borra() }
        try FileManager.default.moveItem(at: casa.file, to: real)
        try FileManager.default.createSymbolicLink(at: casa.file, withDestinationURL: real)
        let app = try casa.sesiones()
        try casa.entra(en: "core-02", clave: "la-de-core-02")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: casa.file.path) == real.path)
        #expect(try SessionFile(contentsOf: real).sessions.map(\.credential) == ["root", "root@core-02"])
        app.reloadIfChanged()
        #expect(app.profile(named: "core-02")?.namedCredential == "root@core-02")
    }
    #endif

    @Test func laMismaNoSeLaCambiaANadie() {
        #expect(SharedPassword(.named("AD"), others: ["core-01"], stored: .found("igual"), typed: "igual") == nil)
        #expect(SharedPassword(.named("AD"), others: ["core-01"], stored: .missing, typed: "nueva") == nil)
        // (con el Llavero bloqueado no se sabe: se pregunta)
        #expect(SharedPassword(.named("AD"), others: ["core-01"], stored: .failed, typed: "nueva") != nil)
    }

    /// El askpass es otro proceso: la app, abierta desde antes, usa la nueva en un «ssh» tecleado dentro de un equipo.
    @Test func laAppSeEnteraDeLaAsignada() throws {
        let casa = try Casa(Self.conNombre, [.named("root"): "la-de-core-01"])
        defer { casa.borra() }
        let app = try casa.sesiones(), a = PasswordAutomation(store: casa.store, ledger: CredentialLedger(storage: MemoryLedgerStorage()))
        a.beginCommand("ssh root@192.0.2.2")
        func primera() -> CredentialRef? {
            app.credentialCandidates(for: PasswordRequest(line: "", account: "root@192.0.2.2"), commandOf: a, defaultCredential: nil).first?.ref
        }
        #expect(primera() == .named("root"))
        try casa.entra(en: "core-02", clave: "la-de-core-02")
        #expect(primera() == .named("root@core-02"))
    }

    /// Con el gestor de sesiones abierto desde antes, «Guardar» no le quita la suya a la que no se ha tocado en él.
    @Test(arguments: [conNombre, dos("  HostName 192.0.2.1\n", "  HostName 192.0.2.2\n", antes: "# @grupo Core\n# @clave-grupo root\n")])
    func elGestorAbiertoNoLeQuitaLaSuya(_ texto: String) async throws {
        let casa = try Casa(texto, [.named("root"): "la-de-core-01"])
        defer { casa.borra() }
        let app = try casa.sesiones(), draft = SessionDraft()
        var falla = true
        let host = SessionDraft.Host(store: { falla ? "sin sitio" : $0.save(to: casa.file) }, sessions: { app }, open: { _ in },
                                     openUnsaved: { _ in }, finish: {})
        func claves() throws -> [String] { try SessionFile(contentsOf: casa.file).sessions.map(\.credential) }
        draft.load(try SessionFile(contentsOf: casa.file), focus: .session("core-01"))
        let deCore01 = try claves()[0]
        try casa.entra(en: "core-02", clave: "la-de-core-02")
        draft.file.sessions[0].summary = "cambiada"
        // (aunque la primera vez no se pueda guardar)
        await draft.save(connect: false, host)
        #expect(draft.dirty)
        falla = false
        await draft.save(connect: false, host)
        #expect(try claves() == [deCore01, "root@core-02"] && !draft.dirty)
        #expect(try SessionFile(contentsOf: casa.file).sessions[0].summary == "cambiada")
        // la que se cambia en el gestor es la que vale
        draft.file.sessions[1].credential = "AD"
        await draft.save(connect: false, host)
        #expect(try claves() == [deCore01, "AD"] && !draft.dirty)
    }

    // MARK: - FTP

    #if !os(Windows)   // (el servidor de prueba va con sockets de Darwin)
    @Test(arguments: [0, 1, 2]) func enFTPSePreguntaIgual(_ boton: Int) async throws {
        let server = try MiniFTPServer(listing: [])
        let casa = try Casa(Self.dos("  HostName 127.0.0.1\n  Port 2121\n  # @tipo ftp\n", "  HostName 127.0.0.1\n  Port \(server.port)\n  # @tipo ftp\n"), [:])
        defer { server.stop(); casa.borra() }
        let ventana = RemoteBrowserTests.Ventana(casa.dir), compartida = CredentialRef.device("root", "127.0.0.1")
        ventana.sessions.ownFile = casa.file
        ventana.sessions.load(from: casa.file)
        try ventana.store.save("la-de-core-01", for: compartida)
        ventana.respuestas = [(boton, "")]
        let p = try #require(ventana.sessions.profile(named: "core-02"))
        let b = RemoteBrowser(route: try ventana.sessions.route(to: p), host: ventana)
        defer { b.shutdown() }
        b.connectFTP(password: "la-de-core-02", save: b.saveTarget)
        for _ in 0..<800 where b.state != .connected { try await Task.sleep(for: .milliseconds(10)) }
        try #require(b.state == .connected)
        let q = try #require(ventana.preguntas.first)
        #expect(q.buttons.count == 3 && q.destructive == 1 && q.title.contains("core-01"))
        #expect(try ventana.store.password(for: compartida) == (boton == 1 ? "la-de-core-02" : "la-de-core-01"))
        #expect(try ventana.store.password(for: .named("root@core-02")) == (boton == 0 ? "la-de-core-02" : nil))
        #expect(b.saveTarget == (boton == 0 ? .named("root@core-02") : compartida))
    }
    #endif

    // MARK: - los formularios

    @Test func unaNuevaNoTomaElNombreDeOtra() {
        func form(_ f: CredentialForm) -> CredentialForm {
            var f = f
            f.fill(from: CredentialUsers(), known: [.named("root"), .device("admin", "192.0.2.1")])
            return f
        }
        var nueva = form(.init(namedOnly: true, usualUser: "root", session: "core-02"))
        #expect(nueva.target == .named("root@core-02"))
        #expect(nueva.namePrompt == L("Si lo dejas vacío, se usa «\("root@core-02")»"))
        nueva.usualUser = "admin"
        #expect(nueva.target == .named("admin") && nueva.namePrompt == L("Si lo dejas vacío, se usa el usuario"))
        // la que se ofrece guardar al teclearla ya trae el nombre; en Ajustes no hay sesión
        #expect(form(.init(namedOnly: true, name: "root", password: "x", session: "core-02")).name == "root@core-02")
        #expect(form(.init(namedOnly: true, usualUser: "root")).target == .named("root-2"))
        // editar la que ya se llama así no le cambia el nombre
        #expect(form(.init(ref: .named("root"))).target == .named("root"))
    }

    @Test func alCambiarlaEnUnaSesionSeDiceDeQuienMasEs() throws {
        let casa = try Casa(Self.conNombre, [:])
        defer { casa.borra() }
        let todas = try casa.sesiones(ajenas: "Host core-09\n  HostName 192.0.2.9\n  User root\n  # @clave root\n")
        let draft = SessionDraft()
        draft.load(try SessionFile(contentsOf: casa.file), focus: .session("core-02"))
        let aviso = try #require(draft.sharing(.named("root"), in: todas))
        #expect(aviso.contains("core-01") && aviso.contains("core-09") && !aviso.contains("core-02"))
        draft.use("propia", users: CredentialUsers())
        #expect(draft.sharing(.named("propia"), in: todas) == nil)
    }
}

/// El archivo de sesiones de la app, en una carpeta de usar y tirar, y el Llavero en memoria.
private struct Casa {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("por-sesion-\(UUID().uuidString)", isDirectory: true)
    let store: MemoryCredentialStore
    /// Lo que hace otra ventana con el archivo mientras se guarda la nueva.
    var alCrear: @Sendable () throws -> Void = {}
    var file: URL { dir.appendingPathComponent("ssh_config") }
    var claves: [String] { get throws { try SessionFile(contentsOf: file).sessions.map(\.credential) } }

    init(_ texto: String, _ claves: [CredentialRef: String]) throws {
        store = MemoryCredentialStore(claves)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try texto.write(to: file, atomically: true, encoding: .utf8)
    }

    func borra() { try? FileManager.default.removeItem(at: dir) }

    /// Las sesiones, leídas del archivo; `ajenas`: las de un ssh_config que no es el de la app.
    @MainActor func sesiones(ajenas: String = "") throws -> SessionManager {
        let m = SessionManager()
        m.ownFile = file
        guard !ajenas.isEmpty else { m.load(from: file); return m }
        let config = dir.appendingPathComponent("config")
        try (String(contentsOf: file, encoding: .utf8) + ajenas).write(to: config, atomically: true, encoding: .utf8)
        m.load(from: config)
        return m
    }

    /// Entra en `sesion`, que sólo acepta `clave`: ssh pregunta hasta tres veces, cada una a un askpass nuevo, y se contesta con
    /// Intro. `enTodas`: a «¿cambiarla en todas?» se dice que sí. `equipo`: el que la pide, si es un salto. `antes`: las sesiones
    /// que leyó una pestaña que ya estaba preguntando.
    @MainActor @discardableResult
    func entra(en sesion: String, clave: String, enTodas: Bool = false, equipo: String? = nil, ajenas: String = "",
               antes: SessionManager? = nil) throws -> Persona {
        let m = try sesiones(ajenas: ajenas), p = try #require(m.profile(named: sesion)), ui = Persona(clave, enTodas: enTodas)
        let env = Askpass.environment(executable: "/x", configPath: nil, session: UUID(), profile: p.name, route: try m.route(to: p))
        let estado = dir.appendingPathComponent(UUID().uuidString), ledger = CredentialLedger(storage: MemoryLedgerStorage())
        for _ in 0..<3 where ui.answers.last != clave {
            _ = Askpass.respond(question: "\(equipo ?? "\(p.effectiveUser)@\(p.endpoint.host)")'s password:", environment: env,
                                manager: try antes ?? sesiones(ajenas: ajenas), store: Llavero(base: store, alCrear: alCrear), ledger: ledger,
                                tty: ui, state: estado, directory: dir,
                                reply: { ui.answers.append($0); return 0 }, hangUp: {})
        }
        return ui
    }
}

/// Escribe siempre la suya y contesta con Intro; a «¿cambiarla en todas?» (la única que Intro no acepta), `enTodas`.
private final class Persona: AskpassUI {
    let clave: String, enTodas: Bool
    var answers: [String] = [], questions: [String] = [], said = ""
    init(_ clave: String, enTodas: Bool) { (self.clave, self.enTodas) = (clave, enTodas) }
    func say(_ s: String) { said += s }
    func read(secret: Bool) -> String? { clave }
    func yesNo(_ question: String, default d: Bool) -> Bool? { questions.append(question); return d || enTodas }
}

/// El de `Casa`; al crear una entrada pasa `alCrear`.
private struct Llavero: CredentialStore {
    let base: MemoryCredentialStore, alCrear: @Sendable () throws -> Void
    func password(for ref: CredentialRef) throws -> String? { try base.password(for: ref) }
    func contains(_ ref: CredentialRef) -> Bool { base.contains(ref) }
    func save(_ password: String, for ref: CredentialRef) throws { try base.save(password, for: ref) }
    func create(_ password: String, for ref: CredentialRef) throws { try base.create(password, for: ref); try alCrear() }
    func delete(_ ref: CredentialRef) throws { try base.delete(ref) }
    func accounts(in service: CredentialRef.Service) throws -> [String] { try base.accounts(in: service) }
}
