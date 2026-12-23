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
