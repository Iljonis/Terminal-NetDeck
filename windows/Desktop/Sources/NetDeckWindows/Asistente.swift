import Foundation
import NetDeckCore
import WinUI

/// El asistente de instalación en la ventana: enseñarlo, cerrarlo y ver la ventana con el tema que se está eligiendo.
extension NetDeckWindows {
    var hayAsistente: Bool { MainActor.assumeIsolated { asistente.view.visibility == .visible } }

    /// `alTerminar`: lo que espera a que se cierre (abrir las pestañas de inicio la primera vez).
    func showAsistente(markSeen: Bool, paso: SetupStep = .welcome, alTerminar: ((NetDeckWindows) -> Void)? = nil) {
        showPanel(nil)
        verAsistente(true)
        MainActor.assumeIsolated { asistente.empezar(en: paso, marcarVisto: markSeen, alTerminar: alTerminar) }
        // (otra vez en la vuelta siguiente: el menú del que sale devuelve el foco al cerrarse)
        _ = try? window?.dispatcherQueue?.tryEnqueue { [weak self] in MainActor.assumeIsolated { self?.asistente.enfocar() } }
    }

    func cerrarAsistente(_ alTerminar: ((NetDeckWindows) -> Void)?) {
        verAsistente(false)
        alTerminar?(self)
        focusTerminal()
    }

    /// Las pestañas, los iconos y la raya de la barra de título se esconden con él: quedan los menús y los botones de Windows.
    private func verAsistente(_ visible: Bool) {
        MainActor.assumeIsolated { asistente.view.visibility = visible ? .visible : .collapsed }
        barraSuperior.visibility = visible ? .collapsed : .visible
        bordeSuperior.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: visible ? 0 : 2)
    }

    /// La ventana entera (menús y barra de título incluidos) con un tema que aún no se ha guardado.
    func probarMarco(_ tema: Theme) {
        temaMarco = tema
        fuenteMarco = settings.fuenteInterfazActual(tema: tema)
        aplicarMarco(tema, fuente: fuenteMarco ?? "")
    }
}
