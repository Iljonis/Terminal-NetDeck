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
        var entradas: [MenuTema.Entrada] = [
            .orden(L("Copiar"), tecla: "Ctrl+Mayús+C", activa: haySeleccion, id: "Terminal_Copiar", acciones.copiar),
        ]
        if let pegar = acciones.pegar {
            entradas.append(.orden(L("Pegar"), tecla: "Ctrl+Mayús+V", activa: acciones.hayTexto, id: "Terminal_Pegar", pegar))
        }
        entradas += [.separador, .orden(L("Seleccionar todo"), id: "Terminal_SeleccionarTodo", acciones.seleccionarTodo)]
        if let buscar = acciones.buscar {
            entradas.append(.orden(L("Buscar en la salida…"), tecla: "Ctrl+Mayús+F", id: "Terminal_Buscar", buscar))
        }
        MenuTema.mostrar(entradas, en: elemento, punto)
    }
}
