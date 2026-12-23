import NetDeckCore
import SwiftTerm
import WinSDK
import WinUI

/// La barra de buscar de una pestaña, arriba a la derecha de su terminal como la de SwiftTerm en el Mac: se busca al
/// escribir, Intro va a la siguiente, Mayús+Intro a la anterior y Esc la cierra. Cada pestaña tiene la suya, que viaja con
/// ella (`VistaTerminal.ponerBarra`). La búsqueda es `TerminalFind` (núcleo). // no verificado en Windows
final class BarraBuscarTerminal {
    let view = Border()
    private(set) var abierta = false
    /// El teclado es de la barra: Ctrl+C, V, X, A y Z son del campo y no del terminal.
    private(set) var conFoco = false

    /// Se está escribiendo en su campo (al momento: `conFoco` llega con el aviso de WinUI, después).
    var tieneTeclado: Bool { abierta && campo.focusState != .unfocused }

    private unowned let tab: PestanaTerminal
    private weak var vista: VistaTerminal?
    private var busca = TerminalFind()
    private var campo = TextBox()
    /// Lo último que se ha buscado en cualquier pestaña (en el Mac, el portapapeles de búsqueda).
    private static var ultimo = ""

    init(_ tab: PestanaTerminal) {
        self.tab = tab
        view.visibility = .collapsed
        view.horizontalAlignment = .right
        view.verticalAlignment = .top
        view.margin = Thickness(left: 8, top: 8, right: 8, bottom: 0)
        view.padding = Thickness(left: 8, top: 6, right: 8, bottom: 6)
        view.maxWidth = 520
        view.cornerRadius = EstiloMac.radio(8)
        view.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        view.gotFocus.addHandler { [weak self] _, _ in self?.conFoco = true }
        view.lostFocus.addHandler { [weak self] _, _ in self?.conFoco = false }
        view.previewKeyDown.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            switch args.key.rawValue {
            case 27: cerrar()
            case 13 where campo.focusState != .unfocused: buscar(atras: GetKeyState(Int32(VK_SHIFT)) < 0)
            default: return
            }
            args.handled = true
        }
    }

    /// Con lo elegido en el terminal o, si no hay nada, con lo último que se buscó.
    func abrir(en vista: VistaTerminal) {
        self.vista = vista
        abierta = true
        let elegido = vista.elegido.map { tab.textoSeleccion(desde: $0.from, hasta: $0.to, rectangular: false) } ?? ""
        busca.term = elegido.isEmpty || elegido.contains(where: \.isNewline) ? Self.ultimo : elegido
        montar()
        view.visibility = .visible
        vista.ponerBarra(self)
        try? view.updateLayout()                                    // (sin tamaño, el campo no acepta el foco)
        _ = try? campo.focus(.keyboard)
        try? campo.selectAll()
        buscar(otra: false)
    }

    /// Lo encontrado se queda elegido y el teclado vuelve al terminal.
    func cerrar() {
        abierta = false
        conFoco = false
        view.visibility = .collapsed
        _ = try? vista?.surface.focus(.programmatic)
    }

    func colocada(en vista: VistaTerminal) { self.vista = vista }

    private func montar() {
        let e = EstiloMac.actual
        view.background = e.fondo
        view.borderBrush = e.acento(alfa: 0.25)
        campo = e.campo(busca.term, indicacion: L("Buscar"), id: "BuscarTerminal_Consulta") { [weak self] texto in
            guard let self, texto != busca.term else { return }     // (`TextChanged` llega también al poner el texto)
            busca.term = texto
            buscar(otra: false)
        }
        campo.minWidth = 200
        AutomationProperties.setName(campo, L("Buscar en la salida…"))
        let piezas: [FrameworkElement] = [
            e.botonSuelto(Glifo.flechaArriba, L("Anterior"), id: "BuscarTerminal_Anterior") { [weak self] in self?.buscar(atras: true) },
            e.botonSuelto(Glifo.flechaAbajo, L("Siguiente"), id: "BuscarTerminal_Siguiente") { [weak self] in self?.buscar() },
            opcion(e, "Aa", L("Distinguir mayúsculas de minúsculas"), "Mayusculas", \.caseSensitive),
            opcion(e, ".*", L("Interpretar como expresión regular"), "Regex", \.isRegex),
            opcion(e, L("Palabra"), L("Sólo palabras completas"), "Palabra", \.wholeWord),
            e.botonSuelto(Glifo.cerrar, L("Cerrar"), id: "BuscarTerminal_Cerrar", tamano: 11) { [weak self] in self?.cerrar() }
        ]
        let fila = PiezasExplorador.enFila([(.star, [campo]), (.auto, [e.enLinea(piezas, separacion: 6)])])
        fila.columnSpacing = 6
        view.child = fila
    }

    private func opcion(_ e: EstiloMac, _ titulo: String, _ ayuda: String, _ id: String,
                        _ valor: WritableKeyPath<TerminalFind, Bool>) -> CheckBox {
        let c = e.casilla(titulo, busca[keyPath: valor], id: "BuscarTerminal_" + id) { [weak self] si in
            self?.busca[keyPath: valor] = si
            self?.buscar(otra: false)
        }
        c.minWidth = 0
        ToolTipService.setToolTip(c, ayuda)
        AutomationProperties.setName(c, ayuda)
        return c
    }

    private func buscar(atras: Bool = false, otra: Bool = true) {
        guard abierta, let vista else { return }
        if !busca.term.isEmpty { Self.ultimo = busca.term }
        let terminal = tab.terminal, todo = tab.todoElTexto
        vista.elegir(busca.find(in: todo.desde.row..<(todo.hasta.row + 1), cols: terminal.cols, from: vista.elegido, backward: atras, again: otra) {
            (tab.filaAbsoluta($0), terminal.getScrollInvariantLine(row: $0)?.isWrapped == true)
        } widths: { tab.filaAbsolutaConAnchos($0).cellWidths })
    }
}
