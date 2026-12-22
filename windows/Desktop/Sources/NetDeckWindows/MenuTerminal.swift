import NetDeckCore
import struct WindowsFoundation.Point
import WinUI

/// El menú del clic derecho en el terminal, con las mismas entradas y en el mismo orden que el del Mac
/// (`NetDeckTerminalView.menu(for:)`): Copiar, Pegar, Seleccionar todo y Buscar en la salida.
enum MenuTerminal {
    struct Acciones {
        var hayTexto: Bool
        var copiar: () -> Void
        /// nil: aquí no se pega (las pestañas sueltas no tienen el pegado seguro).
        var pegar: (() -> Void)?
        var seleccionarTodo: () -> Void
        /// nil: aquí no hay buscador (ídem).
        var buscar: (() -> Void)?
    }

    static func mostrar(en elemento: UIElement, punto: Point, haySeleccion: Bool, _ acciones: Acciones) {
        let menu = MenuFlyout()
        func entrada(_ titulo: String, tecla: String? = nil, activa: Bool = true, id: String, _ accion: @escaping () -> Void) {
            let item = MenuFlyoutItem()
            item.text = titulo
            item.isEnabled = activa
            if let tecla { item.keyboardAcceleratorTextOverride = tecla }
            AutomationProperties.setAutomationId(item, id)
            item.click.addHandler { _, _ in accion() }
            menu.items.append(item)
        }
        entrada(L("Copiar"), tecla: L("Ctrl+Mayús+C"), activa: haySeleccion, id: "Terminal_Copiar", acciones.copiar)
        if let pegar = acciones.pegar {
            entrada(L("Pegar"), tecla: L("Ctrl+Mayús+V"), activa: acciones.hayTexto, id: "Terminal_Pegar", pegar)
        }
        menu.items.append(MenuFlyoutSeparator())
        entrada(L("Seleccionar todo"), id: "Terminal_SeleccionarTodo", acciones.seleccionarTodo)
        if let buscar = acciones.buscar {
            entrada(L("Buscar en la salida…"), tecla: L("Ctrl+Mayús+F"), id: "Terminal_Buscar", buscar)
        }
        try? menu.showAt(elemento, punto)
    }
}
