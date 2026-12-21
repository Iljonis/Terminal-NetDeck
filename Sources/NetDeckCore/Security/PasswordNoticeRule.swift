extension PasswordAutomation.Event {
    /// Lo que queda avisado en la pestaña (la llave y el panel) después de este suceso; nil, nada.
    public var notice: Self? {
        switch self {
        case .typed, .confirmed, .cancelled: nil
        case .suggested, .manual, .failed, .rejected: self
        }
    }

    /// Lo que se dice en la barra de estado de la pestaña `title`; nil, nada.
    public func status(in title: String) -> String? {
        switch self {
        case .typed(let r): L("🔑 «\(r)» escrita en \(title)")
        case .cancelled: L("⎋ Contraseña cancelada")
        case .failed(let r): L("🔑 «\(r)» no ha valido: bloqueada 15 min en todas las pestañas")
        case .rejected(let r): L("🔑 «\(r)» no ha valido: escríbela tú")
        case .manual(.keychainUnavailable):
            L("🔑 No se ha podido leer el Llavero (¿bloqueado?): escribe tú la contraseña en \(title) o elígela en 🔑")
        case .confirmed, .suggested, .manual: nil
        }
    }
}
