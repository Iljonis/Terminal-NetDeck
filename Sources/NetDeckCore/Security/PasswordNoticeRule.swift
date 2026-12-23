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

extension PasswordAutomation.Event {
    /// Lo que dice el panel flotante; la propuesta (`.suggested`) no tiene texto: son botones.
    public var noticeText: String {
        switch self {
        case .manual(let why): L("Piden contraseña: \(Askpass.explain(why)) · o elígela en 🔑")
        case .failed(let r): L("«\(r.account)» no ha valido: bloqueada 15 min en todas las pestañas (cuenta AD)")
        case .rejected(let r): L("«\(r.account)» no ha valido: escríbela tú o elige otra en 🔑")
        case .suggested, .typed, .confirmed, .cancelled: ""
        }
    }
}

extension PasswordAutomation.ManualResult {
    /// Lo que se dice al elegir `ref` en el panel; nil, nada.
    public func chosenStatus(_ ref: CredentialRef) -> String? {
        switch self {
        case .pending:
            L("🔑 Otra autenticación con «\(ref.account)» sigue pendiente; escríbela a mano o, si ya terminó, restablécela en Ajustes → Contraseñas → «Restablecer pendiente»")
        case .missing: L("🔑 «\(ref)» no está en el Llavero")
        case .typed, .notAsked, .busy: nil
        }
    }

    /// Lo que se dice al escribir `ref` a mano (menú 🔑 y botones) en la pestaña `title`; nil, nada.
    public func manualStatus(_ ref: CredentialRef, in title: String) -> String? {
        switch self {
        case .notAsked: L("🔑 Ahí no piden contraseña ahora")
        case .missing: L("🔑 «\(ref)» no está en el Llavero")
        case .busy: L("🔑 Ya se está escribiendo una contraseña en «\(title)»; espera a que conteste")
        case .typed, .pending: nil
        }
    }
}
