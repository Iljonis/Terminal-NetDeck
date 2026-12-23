import NetDeckCore
import WinUI

/// Una sección de Ajustes (`SettingsOverlay.content` del Mac): se abre, se viste otra vez al cambiar de tema y se pinta con
/// cada cambio de los ajustes. // no verificado en Windows
@MainActor
protocol SeccionAjustes: AnyObject {
    /// Su vista, con los datos leídos; nil: no se han podido leer, y ya se ha dicho.
    func abrir() -> FrameworkElement?
    /// Los mismos datos con los colores de ahora.
    func vestir()
    func pintar()
    /// false: tiene cambios sin guardar y se queda.
    func salir() async -> Bool
    /// Ctrl+S.
    func guardar()
}

extension SeccionAjustes {
    func pintar() {}
    func salir() async -> Bool { true }
    func guardar() {}
}

/// Las que son un formulario (`Form { … }.formStyle(.themed)`): cada una pone lo suyo en `rellenar`.
@MainActor
class PaginaAjustes: SeccionAjustes {
    unowned let app: NetDeckWindows
    private(set) var f = Formulario()
    let vista = ScrollViewer()

    init(_ app: NetDeckWindows) {
        self.app = app
        vista.verticalScrollBarVisibility = .auto
        vista.horizontalScrollBarVisibility = .disabled
    }

    var ajustes: AjustesTerminal { app.settings }
    /// El tema que se ve, con sus colores a medida.
    var tema: Theme { ajustes.temaPersonalizado() ?? f.e.tema }

    func rellenar() {}

    func abrir() -> FrameworkElement? {
        montar()
        _ = try? vista.changeView(nil, 0, nil, true)
        return vista
    }

    func vestir() {
        let donde = vista.verticalOffset
        montar()
        _ = try? vista.changeView(nil, donde, nil, true)
    }

    func pintar() { f.pintar() }

    private func montar() {
        f = Formulario()
        rellenar()
        pintar()
        vista.content = f.vista
    }

    /// `$s.campo` del Mac: cada cambio se guarda y se aplica al momento.
    func enlace<V>(_ campo: WritableKeyPath<AjustesTerminal, V>) -> Enlace<V> {
        Enlace(leer: { [app] in app.settings[keyPath: campo] },
               escribir: { [app] valor in app.cambiarAjustes { $0[keyPath: campo] = valor } })
    }

    /// Un interruptor con su nombre a la izquierda (`Toggle`).
    func interruptor(_ titulo: String, id: String, _ campo: WritableKeyPath<AjustesTerminal, Bool>) -> Grid {
        f.e.fila(titulo, f.interruptor(enlace(campo)), id: id)
    }
}
