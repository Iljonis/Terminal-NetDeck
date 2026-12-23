import Foundation

/// El estado que enseña el punto de una pestaña: verde conectada, ámbar conectando o pidiendo una contraseña, rojo
/// cerrada o sin conexión. Lo pintan las dos apps (el Mac con un círculo y, en «Distinguir sin color», una forma;
/// Windows con un punto); aquí están la regla, los colores y las palabras (VoiceOver, Narrador y la ayuda: no sólo el color).
public enum TabStatus: Equatable, Sendable {
    case connected, connecting, needsPassword, failed, closed

    /// El estado de una pestaña de terminal: `exited` manda; si no, conectada sólo cuando ya salió el prompt, y con
    /// un aviso de contraseña delante sigue pidiéndola.
    public static func terminal(exited: Bool, connected: Bool, passwordNotice: Bool) -> TabStatus {
        if exited { return .closed }
        if !connected { return .connecting }
        return passwordNotice ? .needsPassword : .connected
    }

    public func color(_ t: Theme) -> RGB {
        switch self {
        case .connected: t.good
        case .connecting, .needsPassword: t.warning
        case .failed, .closed: t.bad
        }
    }

    public var text: String {
        switch self {
        case .connected: L("conectada")
        case .connecting: L("conectando")
        case .needsPassword: L("pide contraseña")
        case .failed: L("sin conexión")
        case .closed: L("cerrada")
        }
    }
}
