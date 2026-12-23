import Foundation

/// El usuario habitual de cada contraseña con nombre: con cuál se pone sola si es la predeterminada y qué se rellena al
/// elegirla en un equipo sin usuario. No la limita a ese: elegida en un equipo con otro usuario, vale para ese otro.
public struct CredentialUsers: Equatable, Sendable {
    public static let storageKey = "credentialUsers"
    /// Nombre → usuario. Sin entrada: nunca se le puso. Vacío: se le quitó, o la predeterminada de antes no tenía «Usuario
    /// exacto»: no se escribe sola hasta que se le ponga uno.
    public private(set) var byName: [String: String]

    public init(_ byName: [String: String] = [:]) { self.byName = byName }

    public func user(of name: String) -> String? {
        let user = byName[name]?.trimmed ?? ""
        return user.isEmpty ? nil : user
    }

    /// Antes la predeterminada guardaba su usuario aparte: pasa a ser el habitual de esa contraseña.
    public mutating func migrate(defaultName: String, defaultUser: String?) {
        guard !defaultName.isEmpty, byName[defaultName] == nil, let defaultUser else { return }
        byName[defaultName] = defaultUser.trimmed
    }

    public mutating func set(_ user: String, for name: String) {
        byName[name] = user.trimmed
    }

    /// Al hacerla predeterminada sin usuario guardado: el tuyo, como siempre, pero ya anotado (así no cambia si luego se
    /// borra y se crea otra con ese nombre).
    public mutating func adopt(_ name: String, systemUser: String = AppPaths.userName) {
        if !name.isEmpty, byName[name] == nil { byName[name] = systemUser.trimmed }
    }

    /// Lo guardado; sin nada, el «Usuario exacto» de la predeterminada de antes pasa a ser el habitual de esa contraseña.
    public static func load(from d: UserDefaults, systemUser: String = AppPaths.userName) -> CredentialUsers {
        if let stored = d.dictionary(forKey: storageKey) as? [String: String] { return CredentialUsers(stored) }
        var users = CredentialUsers()
        users.migrate(defaultName: d.string(forKey: "defaultCredentialName") ?? "",
                      defaultUser: d.string(forKey: "defaultCredentialUser") ?? systemUser)
        d.set(users.byName, forKey: storageKey)
        return users
    }

    public mutating func rename(_ old: String, to new: String) {
        if old != new, let user = byName.removeValue(forKey: old) { byName[new] = user }
    }

    public mutating func remove(_ name: String) { byName[name] = nil }

    /// Tras guardar en el formulario: el usuario sigue al nombre, y sólo cambia si se ha tocado (así una apagada no se
    /// enciende al renombrarla). `old`: nil si es nueva.
    public mutating func saved(user: String, original: String, from old: String?, to new: String) {
        if let old { rename(old, to: new) }
        if user.trimmed != original.trimmed { set(user, for: new) }
    }

    /// La predeterminada con su usuario; si nunca se le puso, el tuyo (así se escribe nada más elegirla).
    public func defaultCredential(name: String, systemUser: String = AppPaths.userName) -> DefaultCredential? {
        guard !name.isEmpty else { return nil }
        let user = byName[name].map(\.trimmed) ?? systemUser
        return user.isEmpty ? nil : DefaultCredential(name: name, user: user)
    }

    /// Lo que se escribe en «Usuario» al elegirla en un equipo que no tiene ninguno (nil: no se toca).
    public func prefill(for name: String, current: String) -> String? {
        current.trimmed.isEmpty ? user(of: name) : nil
    }
}
