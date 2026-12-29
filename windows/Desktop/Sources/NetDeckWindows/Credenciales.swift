import Foundation
import NetDeckCore
import Observation

/// Las contraseñas guardadas, vistas por la ventana: lo que `CredentialCenter` (núcleo) necesita de ella y las dos hojas que
/// abre quien pide una (Ajustes, las sesiones, las listas, los botones). // no verificado en Windows
@MainActor
extension NetDeckWindows: CredentialHost {
    var sessionFile: SessionFile { (isDemo ? library : (try? SessionFile(contentsOf: SessionFile.defaultURL))) ?? SessionFile() }
    var credentialUsers: CredentialUsers {
        get { settings.usuariosClave }
        set { cambiarAjustes { $0.usuariosClave = newValue } }
    }
    var defaultCredentialName: String {
        get { settings.clavePorDefecto }
        set { cambiarAjustes { $0.clavePorDefecto = newValue } }
    }

    /// (nunca `.editors`: aquí sólo se renombra desde Ajustes, que es la única hoja, y otra ventana es otro proceso)
    var renameBlocker: RenameBlocker? {
        let exploradores = ExploradorSFTP.abiertos
        if ColaTransferencias.compartida.active > 0 || exploradores.contains(where: { $0.esFTP && $0.punto == .connected }) { return .transfers }
        let entrando = todas.contains { ($0.explorador == nil || $0.consola) && $0.route.usesPasswords && !$0.loggedIn && !$0.closed }
            || exploradores.contains { $0.browser.state == .connecting }
            || tunnelManager.states.values.contains { if case .starting = $0 { true } else { false } }
        return entrando ? .login : nil
    }

    func cancelPasswordContexts() { todas.forEach { $0.cancelPasswordContext() } }

    func reloadReferences() {
        recargarSesiones()
        recargarBotones()
    }

    /// Las del Administrador de credenciales; en la demo, unas de ejemplo en memoria y sin ningún archivo detrás.
    func centroDeCredenciales() -> CredentialCenter {
        guard isDemo else { return CredentialCenter(store: KeychainStore(), ledger: ledgerClaves) }
        let nada = FileManager.default.temporaryDirectory.appendingPathComponent("netdeck-demo-\(UUID().uuidString)")
        let claves: [CredentialRef: String] = [.named("AD"): "ejemplo", .named("Red principal"): "ejemplo", .device("tu.usuario", "core-01"): "ejemplo"]
        return CredentialCenter(store: MemoryCredentialStore(claves), ledger: ledgerClaves, paths: .init(sessions: nada, buttons: nada, lists: nada))
    }

    // MARK: - las hojas

    func nuevaCredencial(_ form: CredentialForm, _ acabar: @escaping (CredentialRef, String) -> Void) {
        hojaCredencial.mostrar(form, acabar)
        mostrarSubhoja(hojaCredencial.view)
    }

    /// `aviso`: si también es la de otras sesiones (`SessionDraft.sharing`).
    func cambiarClave(_ ref: CredentialRef, aviso: String?, _ acabar: @escaping (String) -> Void) {
        hojaCambioClave.mostrar(ref, aviso: aviso, acabar)
        mostrarSubhoja(hojaCambioClave.view)
    }

    /// «Desbloquear»: vuelve a escribirse sola; los avisos de su bloqueo, fuera.
    func desbloquear(_ ref: CredentialRef) {
        estado = credenciales.unlock(ref)
        for tab in todas where tab.avisoClave == .failed(ref) || tab.avisoClave == .manual(.recentlyFailed(ref)) { tab.avisoClave = nil }
    }
}

extension NetDeckWindows {
    /// Con cada cambio: la etiqueta de las bloqueadas y la ayuda de los botones. Se llama una vez: se vuelve a apuntar sola.
    func vigilarCredenciales() {
        MainActor.assumeIsolated {
            withObservationTracking {
                _ = (credenciales.accounts, credenciales.blocked)
            } onChange: { [weak self] in
                self?.onUI {
                    $0.refrescarEtiquetas()
                    $0.construirBarraBotones()
                    $0.vigilarCredenciales()
                }
            }
        }
    }

    /// Mientras se renombra una contraseña no se abre nada que la vaya a pedir (como en el Mac).
    func esperaAlRenombrado() -> Bool {
        guard MainActor.assumeIsolated({ credenciales.renaming }) else { return false }
        estado = "✗ " + MainActor.assumeIsolated { CredentialCenter.renamingMessage }
        return true
    }
}
