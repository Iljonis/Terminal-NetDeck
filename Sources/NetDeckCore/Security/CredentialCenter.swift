import Foundation
import Observation

/// Lo que cada app pone para cambiar sus credenciales: sus ajustes, sus archivos y sus conexiones.
@MainActor
public protocol CredentialHost: AnyObject {
    var sessions: SessionManager { get }
    var sessionFile: SessionFile { get }
    var buttons: ButtonFile { get }
    var credentialUsers: CredentialUsers { get set }
    var defaultCredentialName: String { get set }
    /// Lo que impide renombrar ahora mismo.
    var renameBlocker: RenameBlocker? { get }
    /// Olvida lo que las pestañas tengan a medias con una contraseña.
    func cancelPasswordContexts()
    /// Sesiones y botones, leídos otra vez: el renombrado cambia sus archivos.
    func reloadReferences()
}

/// Por qué no se puede renombrar una credencial ahora.
public enum RenameBlocker: Sendable {
    case editors, transfers, login

    public var message: String {
        switch self {
        case .editors: L("Guarda y cierra los otros editores antes de renombrar una credencial")
        case .transfers: L("Desconecta FTP y espera a que terminen las transferencias antes de renombrar")
        case .login: L("Espera a que termine la autenticación pendiente antes de renombrar")
        }
    }
}

/// Las credenciales guardadas (en el Mac, el Llavero; en Windows, el Administrador de credenciales), una para toda la app:
/// qué hay, cuáles están bloqueadas y sus cambios, de uno en uno: renombrar nunca pisa otro secreto ni un borrador.
@MainActor @Observable
public final class CredentialCenter {
    /// Listar puede esperar al sistema: las vistas sólo leen esta copia, compartida entre ventanas.
    public private(set) var accounts: [CredentialRef] = []
    public private(set) var loading = false
    public private(set) var error: String?
    /// Las bloqueadas ahora mismo (el botón «Desbloquear» de la barra de estado).
    public private(set) var blocked: [CredentialRef] = []
    public private(set) var editing = false
    /// Mientras se renombra no se abre nada que vaya a pedir la contraseña.
    public private(set) var renaming = false

    @ObservationIgnored public let store: CredentialStore
    @ObservationIgnored public let ledger: CredentialLedger
    @ObservationIgnored private let paths: CredentialRenamer.Paths
    @ObservationIgnored private var loadID = UUID()
    @ObservationIgnored private var blockedID = UUID()

    /// `paths`: los archivos con referencias que se cambian al renombrar.
    public init(store: CredentialStore, ledger: CredentialLedger, paths: CredentialRenamer.Paths = .standard) {
        self.store = store
        self.ledger = ledger
        self.paths = paths
    }

    // MARK: - la lista

    /// La lista, ya y tras cada cambio; las marcas de bloqueo, cada 5 s: también cambian sin aviso (una lista de equipos
    /// que falla, el fin de los 15 min).
    public func start() {
        refresh()
        Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(5))
                guard let self else { return }
                self.refreshBlocked()
            }
        }
    }

    public func refresh() {
        let id = UUID()
        loadID = id
        loading = true
        Task { [weak self, store] in
            do {
                let found = try await store.accountsInBackground().filter { $0.account != "-" }
                guard let self, self.loadID == id else { return }
                self.accounts = found
                self.error = nil
                self.loading = false
                self.refreshBlocked()
            } catch {
                guard let self, self.loadID == id else { return }
                self.error = error.localizedDescription
                self.loading = false
                ErrorLog.error("llavero", "no se pueden listar las contraseñas: \(error.localizedDescription)")
            }
        }
    }

    public func contains(_ ref: CredentialRef) -> Bool { accounts.contains(ref) }
    /// Sin haberla podido listar, sí: si falta, lo dirá al ir a escribirla.
    public func mayContain(_ ref: CredentialRef) -> Bool { loading || error != nil || contains(ref) }
    /// Los nombres de las que lo tienen.
    public var names: [String] { accounts.filter { $0.service == .named }.map(\.account) }

    /// Mira las marcas fuera del hilo principal (son archivos); una lectura anterior que acabe después no pisa a la última.
    public func refreshBlocked() {
        let id = UUID(), refs = accounts, ledger = ledger
        blockedID = id
        Task { [weak self] in
            let now = await Task.detached { ledger.blocked(among: refs) }.value
            guard let self, self.blockedID == id, self.blocked != now else { return }
            self.blocked = now
        }
    }

    /// «Desbloquear» (barra de estado, Ajustes → Contraseñas): vuelve a escribirse sola. Devuelve lo que se dice.
    public func unlock(_ ref: CredentialRef) -> String {
        // (el botón puede ir hasta 5 s por detrás: si ya caducó y otra pestaña la está probando, no se le quita la reserva)
        if ledger.isBlocked(ref) { ledger.reset(ref) }
        blocked.removeAll { $0 == ref }
        refreshBlocked()                    // (una lectura de antes, aún en marcha, la volvería a enseñar)
        refresh()
        return L("🔑 «\(ref.account)» desbloqueada: vuelve a escribirse sola")
    }

    /// «Restablecer pendiente»: quita la reserva de un login que ya terminó.
    public func releasePending(_ ref: CredentialRef) {
        ledger.reset(ref)
        refresh()
    }

    // MARK: - cambios

    /// Lo que se le dice al usuario cuando intenta conectar a mitad de un renombrado.
    public static var renamingMessage: String { L("Espera a que termine el renombrado de la credencial") }

    /// «Guardar» del formulario: devuelve lo que se le dice al usuario.
    public func save(_ form: CredentialForm, in host: any CredentialHost) async throws -> String {
        let target = form.target
        let message = try await save(from: form.ref, to: target, password: form.password.isEmpty ? nil : form.password, in: host)
        if form.askUser, target.service == .named {
            host.credentialUsers.saved(user: form.usualUser, original: form.originalUser, from: form.ref?.account, to: target.account)
        }
        return message
    }

    /// Sólo la contraseña, sin tocar su nombre; también se olvida su bloqueo por fallo.
    public func replace(_ ref: CredentialRef, with password: String) async throws -> String {
        do { try await store.saveInBackground(password, for: ref) } catch {
            ErrorLog.error("llavero", "no se ha podido cambiar «\(ref.account)»: \(error.localizedDescription)")
            throw error
        }
        ledger.reset(ref)
        refresh()
        return L("Guardada ✓ (\(ref.account))")
    }

    public func delete(_ ref: CredentialRef, in host: any CredentialHost) async throws {
        defer { refresh() }
        try await store.deleteInBackground(ref)
        guard ref.service == .named else { return }
        host.credentialUsers.remove(ref.account)
        if host.defaultCredentialName == ref.account { host.defaultCredentialName = "" }
    }

    private func save(from source: CredentialRef?, to target: CredentialRef, password: String?,
                      in host: any CredentialHost) async throws -> String {
        guard !editing else { throw KeychainError(message: L("Ya se está modificando una credencial")) }
        try CredentialValidation.validateReference(target)
        if let password { try CredentialValidation.validate(password, for: target) }
        editing = true
        defer { editing = false; refresh() }
        if let source, source != target { return try await rename(source, to: target, password: password, in: host) }
        if let password {
            if source == nil { try await store.createInBackground(password, for: target) } else {
                try await store.saveInBackground(password, for: target)
            }
            ledger.reset(target)
        } else if source == nil {
            throw KeychainError(message: L("la contraseña está vacía"))
        }
        return L("Guardada ✓ (\(target.account))")
    }

    private func rename(_ source: CredentialRef, to target: CredentialRef, password: String?,
                        in host: any CredentialHost) async throws -> String {
        let ledger = ledger, pending = KeychainError(message: RenameBlocker.login.message)
        if let blocker = host.renameBlocker { throw KeychainError(message: blocker.message) }
        if case .probing = ledger.state(of: source) { throw pending }
        renaming = true
        defer { renaming = false }
        host.cancelPasswordContexts()
        do {
            _ = try await CredentialRenamer.renameInBackground(from: source, to: target, password: password,
                                                               store: store, paths: paths) {
                guard ledger.copyFailure(from: source, to: target) else { throw pending }
            }
        } catch {
            // (un error parcial conserva las dos entradas; recargar también refleja cualquier referencia conservada)
            host.reloadReferences()
            throw error
        }
        // (antes de la primera espera: la predeterminada nunca se queda un instante sin su usuario)
        if source.service == .named {
            host.credentialUsers.rename(source.account, to: target.account)
            if host.defaultCredentialName == source.account { host.defaultCredentialName = target.account }
        }
        if password != nil { ledger.reset(target) }
        host.reloadReferences()
        // (un ssh_config externo o una sesión que sigue apuntando al usuario/equipo antiguo necesita su entrada)
        guard !host.sessions.uses(source) else {
            return L("Guardada como «\(target.account)». Se conserva «\(source.account)» porque todavía la usa una sesión o configuración externa.")
        }
        do { try await store.deleteInBackground(source) } catch {
            return L("Guardada como «\(target.account)»; no se pudo borrar la entrada anterior: \(error.localizedDescription)")
        }
        return L("Credencial renombrada: \(target.account)")
    }
}

/// La que tecleas en una pestaña y dices que se guarde: la misma regla que en el askpass (`SharedPassword`).
extension CredentialCenter {
    /// El formulario para guardarla: el de cambiar la que usa la sesión, si es sólo suya, o el de una nueva para ella si la comparte (con
    /// otra o con su grupo) o no tiene; luego se le asigna (`assign`). nil: la que usa ya es ésa.
    public func form(for offer: TypedOffer, in host: any CredentialHost) async -> CredentialForm? {
        host.sessions.reloadIfChanged()
        let p = offer.session.flatMap(host.sessions.profile(named:))
        func saving(_ ref: CredentialRef?) -> CredentialForm {
            .init(ref: ref, namedOnly: true, name: offer.name, password: offer.secret, usualUser: p?.effectiveUser ?? "", session: offer.place)
        }
        guard let p else { return saving(nil) }
        let file = host.sessionFile, mine = file.sessions.first { $0.name == p.name }
        switch await store.readInBackground(p.entry) {
        case .found(offer.secret): return nil
        // (como en el askpass: la con nombre que aún no está no se le cambia a nadie, y una sesión ajena no puede tener otra)
        case .missing: return saving(p.entry.service == .named || mine == nil ? p.entry : nil)
        case .found, .failed:
            let ofGroup = mine.flatMap(file.namedCredential)?.fromGroup == true
            return saving(ofGroup || !host.sessions.others(using: p.entry, than: p.stage).isEmpty ? nil : p.entry)
        }
    }

    /// Ya guardada: pasa a ser la de la sesión, si entraba con otra. Devuelve lo que se dice.
    public func assign(_ ref: CredentialRef, to session: String?, in host: any CredentialHost) async -> String? {
        let file = paths.sessions
        guard let session, ref.service == .named, host.sessions.profile(named: session)?.entry != ref,
              SharedPassword.canOwn(session, in: file) else { return nil }
        do { try await Task.detached { try SharedPassword.assign(ref.account, to: session, in: file) }.value } catch {
            return "✗ \(error.localizedDescription)"
        }
        host.reloadReferences()
        return L("asignada a la sesión «\(session)»")
    }
}

extension SessionManager {
    /// ¿La usa alguna sesión, también las de un ssh_config externo? Si no se han podido leer, se da por usada.
    func uses(_ ref: CredentialRef) -> Bool {
        loadError != nil || profiles.contains { profile in
            let used = ref.service == .named ? profile.namedCredential.map(CredentialRef.named)
                : .device(profile.effectiveUser, profile.endpoint.host)
            return used?.isSameEntry(as: ref) ?? false
        }
    }
}
