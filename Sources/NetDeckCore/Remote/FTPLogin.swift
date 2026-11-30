import Foundation

/// Entrar en un explorador FTP con una contraseña guardada (las mismas reglas en el Mac y en Windows). FTP va sin
/// cifrar: sólo vale la de usuario@equipo o la con nombre («# @clave») de esa sesión; nunca la por defecto (la cuenta
/// AD) ni la de un salto, que acabarían viajando en claro. Sin reservarla ni esperar a otras pestañas, y un rechazo
/// te la pide a ti sin bloquearla (es de la sesión: regla de CLAUDE.md).
public enum FTPLogin {
    /// El usuario con el que se entra: el de la ruta, el de su sesión o el tuyo.
    @MainActor public static func user(_ route: ConnectionRoute, sessions: SessionManager) -> String {
        route.target.user ?? sessions.profile(named: route.sessionName ?? "")?.effectiveUser ?? AppPaths.userName
    }

    public static func request(user: String, host: String) -> PasswordRequest {
        PasswordRequest(line: "", account: "\(user)@\(host)")
    }

    /// Las que se pueden probar (sin mirar aún si están en el Llavero).
    @MainActor public static func candidates(_ route: ConnectionRoute, user: String, sessions: SessionManager) -> [CredentialCandidate] {
        let own = sessions.profile(named: route.sessionName ?? "")?.namedCredential.map(CredentialRef.named)
        return sessions.credentialCandidates(for: request(user: user, host: route.target.host), route: route,
                                             defaultCredential: nil, trustAccount: true)
            .filter { $0.ref == .device(user, route.target.host) || ($0.ref == own && $0.origin == .sessionNamed) }
    }

    /// Dónde se guarda la que se escribe: la con nombre de la sesión o la de usuario@equipo.
    @MainActor public static func saveTarget(_ route: ConnectionRoute, user: String, sessions: SessionManager) -> CredentialRef {
        if let n = sessions.profile(named: route.sessionName ?? "")?.namedCredential { return .named(n) }
        return .device(user, route.target.host)
    }

    /// La guardada que se usa (el Llavero se lee fuera del hilo principal); nil si no hay ninguna que valga: se pide.
    public static func saved(_ candidates: [CredentialCandidate], user: String, host: String, store: any CredentialStore,
                             policy: CredentialPolicy) async -> (ref: CredentialRef, password: String)? {
        let have = await store.availableInBackground(candidates)
        guard case .inject(let c) = policy.decide(request(user: user, host: host), commandUser: nil, candidates: have,
                                                  isBlocked: { _ in false }),
              let pw = await store.passwordInBackground(for: c) else { return nil }
        return (c, pw)
    }
}
