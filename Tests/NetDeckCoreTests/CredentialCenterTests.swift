import Foundation
import Testing
@testable import NetDeckCore

/// Guardar, renombrar y borrar contraseñas: lo mismo en las dos apps, sin tocar el Llavero ni los archivos de verdad.
@Suite @MainActor struct CredentialCenterTests {
    private final class App: CredentialHost {
        let center: CredentialCenter
        let sessions = SessionManager(profiles: [])
        let files: CredentialRenamer.Paths
        var buttons = ButtonFile()
        var credentialUsers = CredentialUsers()
        var defaultCredentialName = ""
        var renameBlocker: RenameBlocker?
        private(set) var cancelled = 0

        init(_ items: [CredentialRef: String] = [:], sessions text: String = "") throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("credenciales-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            files = .init(sessions: folder.appendingPathComponent("sesiones"), buttons: folder.appendingPathComponent("botones.txt"),
                          lists: folder.appendingPathComponent("listas.json"))
            center = CredentialCenter(store: MemoryCredentialStore(items), ledger: CredentialLedger(storage: MemoryLedgerStorage()), paths: files)
            try Data(text.utf8).write(to: files.sessions)
            sessions.ownFile = files.sessions
            reloadReferences()
        }
        deinit { try? FileManager.default.removeItem(at: files.sessions.deletingLastPathComponent()) }

        var sessionFile: SessionFile { (try? SessionFile(contentsOf: files.sessions)) ?? SessionFile() }
        func cancelPasswordContexts() { cancelled += 1 }
        func reloadReferences() { sessions.load(from: files.sessions) }
        func password(_ ref: CredentialRef) -> String? { try? center.store.password(for: ref) }
    }

    private static let sesion = "Host core-01\n    HostName 192.0.2.11\n    User tu.usuario\n    # @clave Red\n"

    @Test func unaNuevaSinNombreSeLlamaComoSuUsuario() async throws {
        let app = try App(), editing = app.center
        var form = CredentialForm(namedOnly: true)
        #expect(form.missing == L("Para guardar, escribe el usuario.") && form.nameTitle == L("Nombre (opcional)"))
        form.usualUser = " tu.usuario "
        (form.password, form.repeated) = ("de prueba", "de prueba")
        #expect(form.state == .ready && form.target == .named("tu.usuario"))
        let mensaje = try await editing.save(form, in: app)
        #expect(mensaje == L("Guardada ✓ (\("tu.usuario"))"))
        #expect(app.password(.named("tu.usuario")) == "de prueba" && app.credentialUsers.user(of: "tu.usuario") == "tu.usuario")
        // (y la lista se lee otra vez sola)
        try await espera { editing.accounts == [.named("tu.usuario")] }
        #expect(!editing.editing)
        // (ya existe: una nueva nunca la pisa)
        form.password = "otra"
        await #expect(throws: (any Error).self) { try await editing.save(form, in: app) }
        #expect(app.password(.named("tu.usuario")) == "de prueba")
    }

    @Test func laDeUnEquipoSeParteEnUsuarioYEquipo() {
        let form = CredentialForm(ref: .device("tu.usuario@ejemplo", "192.0.2.11"))
        #expect(form.user == "tu.usuario@ejemplo" && form.host == "192.0.2.11" && form.service == .device)
        #expect(form.state == .unchanged && form.title == L("Editar credencial"))
    }

    @Test func cambiarSoloElUsuarioConservaLaClave() async throws {
        let red = CredentialRef.named("Red"), app = try App([red: "de prueba"]), editing = app.center
        app.credentialUsers.set("antes", for: "Red")
        var form = CredentialForm(ref: red)
        form.fill(from: app.credentialUsers)
        #expect(form.usualUser == "antes" && form.state == .unchanged)
        form.usualUser = "tu.usuario"
        _ = try await editing.save(form, in: app)
        #expect(app.credentialUsers.user(of: "Red") == "tu.usuario" && app.password(red) == "de prueba")
    }

    @Test func renombrarLlevaSesionesUsuarioYPredeterminada() async throws {
        let app = try App([.named("Red"): "de prueba"], sessions: Self.sesion), editing = app.center
        app.credentialUsers.set("tu.usuario", for: "Red")
        app.defaultCredentialName = "Red"
        var form = CredentialForm(ref: .named("Red"))
        form.fill(from: app.credentialUsers)
        form.name = "Red nueva"
        let mensaje = try await editing.save(form, in: app)
        #expect(mensaje == L("Credencial renombrada: \("Red nueva")"))
        #expect(app.password(.named("Red")) == nil && app.password(.named("Red nueva")) == "de prueba")
        #expect(app.sessions.profiles.first?.namedCredential == "Red nueva" && app.cancelled == 1)
        #expect(app.credentialUsers.user(of: "Red nueva") == "tu.usuario" && app.defaultCredentialName == "Red nueva")
        #expect(!editing.renaming && !editing.editing)
    }

    @Test func laAnteriorSeConservaSiOtroSshConfigLaUsa() async throws {
        let vieja = CredentialRef.device("tu.usuario", "192.0.2.11")
        let app = try App([vieja: "de prueba"], sessions: Self.sesion), editing = app.center
        var form = CredentialForm(ref: vieja)
        form.host = "192.0.2.12"
        let mensaje = try await editing.save(form, in: app)
        #expect(mensaje.contains(vieja.account) && app.password(vieja) == "de prueba")
        #expect(app.password(.device("tu.usuario", "192.0.2.12")) == "de prueba")
    }

    @Test func conAlgoAMediasNoSeRenombra() async throws {
        let app = try App([.named("Red"): "de prueba"], sessions: Self.sesion), editing = app.center
        var form = CredentialForm(ref: .named("Red"))
        form.name = "Otra"
        app.renameBlocker = .transfers
        await #expect(throws: KeychainError(message: RenameBlocker.transfers.message)) { try await editing.save(form, in: app) }
        app.renameBlocker = nil
        _ = editing.ledger.beginProbe(.named("Red"))
        await #expect(throws: KeychainError(message: RenameBlocker.login.message)) { try await editing.save(form, in: app) }
        #expect(app.password(.named("Otra")) == nil && app.sessions.profiles.first?.namedCredential == "Red" && !editing.renaming)
    }

    @Test func borrarQuitaSuUsuarioYLaPredeterminada() async throws {
        let app = try App([.named("Red"): "de prueba"]), editing = app.center
        app.credentialUsers.set("tu.usuario", for: "Red")
        app.defaultCredentialName = "Red"
        try await editing.delete(.named("Red"), in: app)
        #expect(app.password(.named("Red")) == nil && app.credentialUsers.byName.isEmpty && app.defaultCredentialName.isEmpty)
    }

    @Test func cambiarLaClaveOlvidaSuBloqueo() async throws {
        let red = CredentialRef.named("Red"), app = try App([red: "vieja"]), editing = app.center
        editing.ledger.markFailed(red)
        _ = try await editing.replace(red, with: "nueva")
        #expect(app.password(red) == "nueva" && !editing.ledger.isBlocked(red))
    }

    // MARK: - la que se teclea en una pestaña

    /// Las dos primeras comparten la suya, la última usa la de su grupo y «Falta» aún no está guardada.
    private static let siete = """
    Host core-01
      HostName 192.0.2.1
      User root
      # @clave Red
    Host core-02
      HostName 192.0.2.2
      User root
      # @clave Red
    Host core-03
      HostName 192.0.2.3
      User root
      # @clave Suya
    Host core-04
      HostName 192.0.2.4
      User root
    Host core-05
      HostName 192.0.2.5
      User root
    Host core-06
      HostName 192.0.2.6
      User root
      # @clave Falta
    # @grupo Sede
    # @clave-grupo Sede
    Host core-07
      HostName 192.0.2.7
      User root
    """
    private static let guardadas: [CredentialRef] = [.named("root"), .named("Red"), .named("Suya"), .named("Sede"), .device("root", "192.0.2.4")]

    /// «Guardar…» en el aviso, como en las dos apps: la hoja ya rellena, su «Guardar» y la asignación. nil: no hay nada que guardar.
    private func guarda(_ clave: String, en sesion: String, _ app: App) async throws -> (ref: CredentialRef, asignada: String?)? {
        let equipo = "192.0.2." + sesion.suffix(1)
        let tab = PestanaFalsa(.init(title: sesion, target: .init(user: "root", host: equipo), sessionName: sesion))
        let oferta = try #require(TypedOffer(.init(secret: clave, account: "root@\(equipo)", row: 0, at: Date()), in: tab))
        guard var form = await app.center.form(for: oferta, in: app) else { return nil }
        form.fill(from: app.credentialUsers, known: try app.center.store.accounts(in: .named).map(CredentialRef.named))
        #expect(form.state == .ready)
        _ = try await app.center.save(form, in: app)
        return (form.target, await app.center.assign(form.target, to: sesion, in: app))
    }

    /// Cambia la que usa la sesión si es sólo suya; si la comparte, es la del grupo o no tiene, una nueva que se le asigna.
    @Test(arguments: [("core-01", CredentialRef.named("root@core-01"), true), ("core-03", .named("Suya"), false),
                      ("core-04", .device("root", "192.0.2.4"), false), ("core-05", .named("root@core-05"), true),
                      ("core-06", .named("Falta"), false), ("core-07", .named("root@core-07"), true)])
    func laTecleadaEsLaQueUsaraSuSesion(_ sesion: String, _ ref: CredentialRef, _ nueva: Bool) async throws {
        let app = try App(Dictionary(uniqueKeysWithValues: Self.guardadas.map { ($0, "vieja") }), sessions: Self.siete)
        let hecho = try await guarda("la nueva", en: sesion, app)
        #expect(hecho?.ref == ref && hecho?.asignada == (nueva ? L("asignada a la sesión «\(sesion)»") : nil))
        #expect(app.sessions.profile(named: sesion)?.entry == ref && app.password(ref) == "la nueva")
        #expect(Self.guardadas.allSatisfy { $0 == ref || app.password($0) == "vieja" })
        #expect(try (String(contentsOf: app.files.sessions, encoding: .utf8) == Self.siete) == !nueva)
        // (ya es ésa: no hay nada que guardar)
        #expect(try await guarda("la nueva", en: sesion, app) == nil)
    }

    /// Una de un ssh_config ajeno no puede tener la suya: va a la de su usuario y su equipo, como en el askpass.
    @Test func laTecleadaEnUnaAjenaEsLaDeSuEquipo() async throws {
        let app = try App([.named("root"): "vieja"]), ajeno = app.files.sessions.appendingPathExtension("ajeno")
        try Data("Host core-01\n  HostName 192.0.2.1\n  User root\n".utf8).write(to: ajeno)
        app.sessions.load(from: ajeno)
        let hecho = try await guarda("la nueva", en: "core-01", app)
        #expect(hecho?.ref == .device("root", "192.0.2.1") && hecho?.asignada == nil && app.password(.named("root")) == "vieja")
    }

    /// El askpass, que es otro proceso, acaba de darle la suya: se cambia ésa.
    @Test func laTecleadaCuentaConLoQueHaHechoElAskpass() async throws {
        let app = try App([.named("Red"): "vieja", .named("root@core-01"): "vieja"], sessions: Self.siete)
        try SharedPassword.assign("root@core-01", to: "core-01", in: app.files.sessions)
        #expect(try await guarda("la nueva", en: "core-01", app)?.ref == .named("root@core-01"))
        #expect(app.password(.named("root@core-01")) == "la nueva" && app.password(.named("Red")) == "vieja")
    }

    @Test func lasBloqueadasSeVenYSeDesbloquean() async throws {
        let red = CredentialRef.named("Red"), app = try App([red: "de prueba"]), center = app.center
        #expect(center.mayContain(red) == false && center.names.isEmpty)
        center.ledger.markFailed(red)
        center.refresh()
        #expect(center.loading && center.mayContain(.named("cualquiera")))
        try await espera { center.blocked == [red] }
        #expect(center.names == ["Red"] && !center.mayContain(.named("cualquiera")))
        #expect(center.unlock(red).hasPrefix("🔑"))
        #expect(center.blocked.isEmpty && !center.ledger.isBlocked(red))
    }

    /// Lo que se hace fuera del hilo principal, con margen de sobra para la CI.
    private func espera(_ condicion: () -> Bool) async throws {
        for _ in 0..<3000 where !condicion() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(condicion())
    }

    @Test func seDiceDondeSeUsaCadaUna() throws {
        let app = try App(sessions: Self.sesion)
        app.credentialUsers.set("tu.usuario", for: "Red")
        app.defaultCredentialName = "Red"
        let usage = CredentialUsage(app)
        #expect(usage.detail(.named("Red")) == "tu.usuario · " + L("Se usa en: ") + L("sesiones: \("core-01")") + " · " + L("por defecto"))
        #expect(usage.detail(.device("tu.usuario", "192.0.2.11")) == L("Se usa en: ") + L("sesiones: \("core-01")"))
        #expect(usage.detail(.named("Otra")) == L("Todavía no se usa: elígela al editar una sesión, o hazla la predeterminada."))
        #expect(usage.deletion(.named("Otra")).hasSuffix(L("No se puede deshacer.")))
    }
}
