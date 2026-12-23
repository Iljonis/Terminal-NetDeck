import Foundation
import Observation

/// El explorador SFTP al lado del terminal de una pestaña ssh, en las dos apps: su propia conexión (ssh -s sftp con la
/// misma ruta, «-F», saltos y askpass que el terminal: `SFTPPanel.route`), aparte del proceso del terminal. Si falla, se
/// desconecta o se cancela, sólo lo nota el panel; ocultarlo no cierra nada y cerrar la pestaña lo cierra todo (`close`).
@MainActor @Observable
public final class SFTPSidePanel {
    public let key: String
    public var visible: Bool
    public var width: Double
    public private(set) var browser: RemoteBrowser?
    /// Por qué no hay explorador (la pestaña llega por un salto «a mano»…).
    public private(set) var unavailable: String?
    /// Conectar cuando entre el terminal (no a la vez que pide su contraseña).
    public var waitingForLogin = false
    @ObservationIgnored private weak var host: (any RemoteBrowserHost)?
    @ObservationIgnored private let fixedRoute: ConnectionRoute?

    /// `route`: la del explorador ya hecha (sólo las capturas); si no, sale de la del terminal al abrirse.
    public init(key: String, layout: SFTPPanelLayout, host: any RemoteBrowserHost, route: ConnectionRoute? = nil) {
        self.key = key
        visible = layout.visible
        width = layout.width
        self.host = host
        fixedRoute = route
    }

    public var layout: SFTPPanelLayout { SFTPPanelLayout(visible: visible, width: width) }

    /// Su pestaña ha pasado a otra ventana: el explorador, con ella (la conexión sigue).
    public func retarget(_ h: any RemoteBrowserHost) {
        host = h
        browser?.retarget(h)
    }

    /// El explorador de la ruta del terminal de ahora (si la pestaña ha cambiado de ruta, uno nuevo).
    public func prepare(for terminal: ConnectionRoute) {
        guard let host else { return }
        do {
            let r = try fixedRoute ?? SFTPPanel.route(for: terminal)
            unavailable = nil
            if let b = browser, b.route == r { return }
            browser?.shutdown()
            browser = RemoteBrowser(route: r, host: host)
        } catch {
            browser?.shutdown()
            browser = nil
            unavailable = error.localizedDescription
        }
    }

    /// Mostrar: conecta ya si el terminal ha entrado (`now`: o si se pide); si no, en cuanto entre.
    public func show(for terminal: ConnectionRoute, now: Bool) {
        visible = true
        prepare(for: terminal)
        guard let b = browser else { return }
        if now || fixedRoute != nil {
            waitingForLogin = false
            if b.state == .idle { b.connect() }
        } else if b.state == .idle {
            waitingForLogin = true
        }
    }

    /// El terminal ha entrado: si se estaba esperando, se conecta.
    public func terminalLoggedIn(_ terminal: ConnectionRoute) {
        guard visible, waitingForLogin else { return }
        show(for: terminal, now: true)
    }

    public func retry(for terminal: ConnectionRoute) {
        browser?.disconnect()
        show(for: terminal, now: true)
    }

    /// Al cerrar la pestaña: su ssh, sus lecturas y las copias de edición sin nada pendiente.
    public func close() {
        browser?.shutdown()
        browser = nil
        waitingForLogin = false
    }
}
