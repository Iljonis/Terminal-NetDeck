import Foundation
import NetDeckCore
import SwiftTerm
import WinSDK
import struct WindowsFoundation.Point
import WinUI

/// La selección con el ratón de una `VistaTerminal`: arrastrar, ⌥ (Alt) + arrastrar en bloque, doble clic para una
/// palabra y triple clic para la línea (y arrastrando después, por palabras o por líneas). La pinta en su propia capa, debajo
/// del texto.
///
/// Las filas se guardan absolutas (`PestanaTerminal.primeraFilaAbsoluta`), no de pantalla: así la selección se queda en
/// su texto al mover la rueda o al llegar salida nueva, y al arrastrar por encima o por debajo del terminal éste se
/// desplaza solo para seguir seleccionando (el autor, el 09-12: «va a trompicones y no se queda seleccionado ni sube ni
/// baja»). Antes eran filas de pantalla y cualquier desplazamiento la borraba.
final class SeleccionTerminal {
    /// La capa con las marcas de la selección; la vista la pone entre los fondos y el texto.
    let capa = Canvas()
    weak var tab: PestanaTerminal?
    var copiarAlSeleccionar = false
    /// Dónde acaba la palabra de un doble clic (`WordSelection`).
    var separadores = WordSelection.defaultSeparators
    /// El color del tema elegido para la selección; sin él, el del estilo de la ventana (`colorTema`).
    var color: RGB? { didSet { if color != oldValue { pintar() } } }
    var colorTema: (() -> RGB?)?
    /// Se llama al pulsar con el botón izquierdo, antes de empezar a seleccionar (activa el panel y le da el foco).
    var alPulsar: (() -> Void)?
    /// Clic derecho (menú del terminal o pegar, según Ajustes), con el punto dentro de la superficie. Devuelve si lo ha usado.
    var alClicDerecho: ((Point) -> Bool)?
    /// Arrastrando fuera del terminal: desplaza tantas filas (negativo, hacia arriba) y la vista se repinta.
    var alAutodesplazar: ((Int) -> Void)?
    var anchoCelda = 8.25
    var altoCelda = 19.0
    private weak var surface: Border?
    private weak var contenido: UIElement?
    private var desde: (row: Int, col: Int)?
    private var hasta: (row: Int, col: Int)?
    private var arrastrando = false
    private var rectangular = false
    private var clics = ClickCounter()
    /// Lo elegido con un doble o un triple clic: sigue entero mientras se arrastra.
    private var porClics: (veces: Int, elegido: WordSelection.Span)?
    /// Dónde está el ratón (respecto a `contenido`) mientras se arrastra, para el desplazamiento automático.
    private var ultimoPunto: Point?
    private var autodesplazamiento: Task<Void, Never>?

    var tieneSeleccion: Bool {
        guard let desde, let hasta else { return false }
        return desde != hasta
    }

    init() {
        capa.isHitTestVisible = false
    }

    /// Engancha el ratón de `surface`; las posiciones se miden respecto a `contenido` (la rejilla de celdas).
    func conectar(surface: Border, contenido: UIElement) {
        self.surface = surface
        self.contenido = contenido
        surface.pointerPressed.addHandler { [weak self] _, args in
            guard let self, let args, let contenido = self.contenido,
                  let punto = try? args.getCurrentPoint(contenido) else { return }
            if paraLaAplicacion, punto.properties.isLeftButtonPressed || punto.properties.isRightButtonPressed {
                empezarInforme(args, derecho: punto.properties.isRightButtonPressed, en: punto.position)
                return
            }
            // (el clic derecho, aquí y no con `rightTapped`: ese gesto WinUI a veces no lo da, p. ej. justo después de
            // un arrastre con el puntero capturado, y el pegado parecía «desactivarse solo»)
            if punto.properties.isRightButtonPressed, !arrastrando {
                if let superficie = self.surface, let donde = try? args.getCurrentPoint(superficie),
                   alClicDerecho?(donde.position) == true {
                    args.handled = true
                }
                return
            }
            guard punto.properties.isLeftButtonPressed else { return }
            alPulsar?()
            limpiar()
            rectangular = GetKeyState(Int32(VK_MENU)) < 0
            guard let celda = celda(en: punto.position) else { return }
            args.handled = true
            // WinUI no da el número de clics: se cuentan con el tiempo de doble clic del sistema.
            let veces = clics.click(at: Double(GetTickCount64()) / 1000, row: celda.row,
                                    col: Int((Double(punto.position.x) / anchoCelda).rounded(.down)),
                                    interval: Double(GetDoubleClickTime()) / 1000)
            if veces > 1, !rectangular, let elegido = alcance(veces, en: punto.position, alPulsar: true) {
                porClics = (veces, elegido)
                (desde, hasta) = elegido
                pintar()
            } else {
                desde = celda
                hasta = celda
            }
            arrastrando = true
            ultimoPunto = punto.position
            _ = try? self.surface?.capturePointer(args.pointer)   // (self.: el parámetro haría un ciclo de retención)
        }
        surface.pointerMoved.addHandler { [weak self] _, args in
            guard let self, let args, let contenido = self.contenido,
                  let punto = try? args.getCurrentPoint(contenido) else { return }
            if informando {
                informarMovimiento(en: punto.position)
                return
            }
            guard arrastrando else {
                if paraLaAplicacion { informarMovimiento(en: punto.position, sinBoton: true) }
                return
            }
            // Si el botón ya no está pulsado es que la suelta se perdió (fuera de la ventana, la captura falló o un
            // repintado se la llevó): se cierra el arrastre en vez de dejar la selección pegada al ratón.
            guard punto.properties.isLeftButtonPressed else {
                terminarArrastre(args.pointer)
                return
            }
            ultimoPunto = punto.position
            seguir(hasta: punto.position)
            vigilarBorde()
        }
        surface.pointerReleased.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            if informando {
                terminarInforme(args)
                return
            }
            guard arrastrando else { return }
            terminarArrastre(args.pointer)
            args.handled = true
        }
        surface.pointerCaptureLost.addHandler { [weak self] _, _ in
            self?.terminarArrastre(nil)
            self?.informando = false
        }
    }

    // MARK: - reporte de ratón (vim, tmux, mc…)

    /// Con el modo de ratón de la aplicación activo, los clics y la rueda son para ella y no seleccionan ni desplazan;
    /// con Mayús, el terminal selecciona (como en el Mac).
    var paraLaAplicacion: Bool {
        guard let tab, tab.terminal.mouseMode != .off else { return false }
        return GetKeyState(Int32(VK_SHIFT)) >= 0
    }
    private var informando = false
    private var botonInformado = 0
    private var ultimaCeldaInformada: (col: Int, fila: Int)?

    private func informar(boton: Int, soltar: Bool = false, movimiento: Bool = false, en punto: Point) {
        guard let terminal = tab?.terminal else { return }
        let col = min(max(0, Int(Double(punto.x) / anchoCelda)), terminal.cols - 1)
        let fila = min(max(0, Int(Double(punto.y) / altoCelda)), terminal.rows - 1)
        let banderas = terminal.encodeButton(button: boton, release: soltar, shift: false,
                                             meta: GetKeyState(Int32(VK_MENU)) < 0, control: GetKeyState(Int32(VK_CONTROL)) < 0)
        if movimiento {
            terminal.sendMotion(buttonFlags: banderas, x: col, y: fila, pixelX: Int(punto.x), pixelY: Int(punto.y))
        } else {
            terminal.sendEvent(buttonFlags: banderas, x: col, y: fila, pixelX: Int(punto.x), pixelY: Int(punto.y))
        }
        ultimaCeldaInformada = (col, fila)
    }

    private func empezarInforme(_ args: WinUI.PointerRoutedEventArgs, derecho: Bool, en posicion: Point) {
        alPulsar?()
        limpiar()
        informando = true
        botonInformado = derecho ? 2 : 0
        informar(boton: botonInformado, en: posicion)
        args.handled = true
        _ = try? surface?.capturePointer(args.pointer)
    }

    /// Sin botón pulsado sólo lo pide el modo «cualquier movimiento» (1003), y va como una suelta, como en el Mac.
    private func informarMovimiento(en punto: Point, sinBoton: Bool = false) {
        guard let terminal = tab?.terminal,
              sinBoton ? terminal.mouseMode.sendMotionEvent() : terminal.mouseMode.sendButtonTracking() else { return }
        let col = Int(Double(punto.x) / anchoCelda), fila = Int(Double(punto.y) / altoCelda)
        guard ultimaCeldaInformada?.col != col || ultimaCeldaInformada?.fila != fila else { return }
        informar(boton: sinBoton ? 0 : botonInformado, soltar: sinBoton, movimiento: true, en: punto)
    }

    private func terminarInforme(_ args: WinUI.PointerRoutedEventArgs) {
        informando = false
        if let punto = try? args.getCurrentPoint(contenido) {
            informar(boton: botonInformado, soltar: true, en: punto.position)
        }
        try? surface?.releasePointerCapture(args.pointer)
        args.handled = true
    }

    /// La rueda, como botones 4 y 5 del ratón (una vez por muesca). Devuelve si era para la aplicación.
    func informarRueda(_ args: WinUI.PointerRoutedEventArgs) -> Bool {
        guard paraLaAplicacion, let contenido, let punto = try? args.getCurrentPoint(contenido) else { return false }
        let muescas = max(1, abs(Int(punto.properties.mouseWheelDelta)) / 120)
        for _ in 0..<muescas {
            informar(boton: punto.properties.mouseWheelDelta > 0 ? 4 : 5, en: punto.position)
        }
        args.handled = true
        return true
    }

    func limpiar() {
        desde = nil
        hasta = nil
        porClics = nil
        arrastrando = false
        pararAutodesplazamiento()
        capa.children.clear()
    }

    /// La vista lo llama en cada repintado: sólo rehace las marcas si el terminal se ha movido (rueda o salida nueva).
    func seguirDesplazamiento() {
        guard tieneSeleccion, let tab, tab.primeraFilaAbsoluta != superiorPintado else { return }
        pintar()
    }
    private var superiorPintado: Int?

    /// Pinta sólo las filas seleccionadas que están ahora en pantalla.
    func pintar() {
        capa.children.clear()
        superiorPintado = tab?.primeraFilaAbsoluta
        guard tieneSeleccion, let desde, let hasta, let tab, let relleno = color ?? colorTema?() else { return }
        let (a, b) = desde <= hasta ? (desde, hasta) : (hasta, desde)
        let bloque = BlockSelection(from: a, to: b)
        let superior = tab.primeraFilaAbsoluta
        let primera = max(a.row, superior)
        let ultima = min(b.row, superior + tab.terminal.rows - 1)
        guard primera <= ultima else { return }
        let pincel = EstiloMac.pincel(relleno, alfa: 0.7)
        for fila in primera...ultima {
            let inicio = rectangular ? bloque.cols.lowerBound : (fila == a.row ? a.col : 0)
            let fin = rectangular ? bloque.cols.upperBound + 1 : (fila == b.row ? b.col : tab.terminal.cols)
            guard fin > inicio else { continue }
            let marca = Border()
            marca.width = Double(fin - inicio) * anchoCelda
            marca.height = altoCelda
            marca.background = pincel
            Canvas.setLeft(marca, Double(inicio) * anchoCelda)
            Canvas.setTop(marca, Double(fila - superior) * altoCelda)
            capa.children.append(marca)
        }
    }

    /// Lo elegido, de principio a fin; lo pone la barra de buscar con lo que encuentra.
    var elegido: WordSelection.Span? {
        get {
            guard tieneSeleccion, let desde, let hasta else { return nil }
            return desde <= hasta ? (desde, hasta) : (hasta, desde)
        }
        set {
            limpiar()
            rectangular = false
            (desde, hasta) = (newValue?.from, newValue?.to)
            pintar()
        }
    }

    /// «Seleccionar todo»: el historial entero y la pantalla.
    func seleccionarTodo() {
        guard let tab else { return }
        rectangular = false
        (desde, hasta) = tab.todoElTexto
        pintar()
        if copiarAlSeleccionar { copiar() }
    }

    @discardableResult
    func copiar() -> Bool {
        guard tieneSeleccion, let desde, let hasta, let tab else { return false }
        let texto = tab.textoSeleccion(desde: desde, hasta: hasta, rectangular: rectangular)
        return VistaTerminal.escribirPortapapeles(texto)
    }

    private func terminarArrastre(_ puntero: WinUI.Pointer?) {
        guard arrastrando else { return }
        arrastrando = false
        pararAutodesplazamiento()
        if let puntero { try? surface?.releasePointerCapture(puntero) }
        if copiarAlSeleccionar { copiar() }
    }

    // MARK: - desplazamiento automático al arrastrar fuera del terminal

    /// Filas por paso según lo lejos que esté el ratón del borde: 0 si está dentro.
    private func pasoBorde() -> Int {
        guard let ultimoPunto, let tab else { return 0 }
        let y = Double(ultimoPunto.y)
        let alto = Double(tab.terminal.rows) * altoCelda
        if y < 0 { return -min(5, 1 + Int(-y / altoCelda)) }
        if y > alto { return min(5, 1 + Int((y - alto) / altoCelda)) }
        return 0
    }

    private func vigilarBorde() {
        guard pasoBorde() != 0, autodesplazamiento == nil else { return }
        autodesplazamiento = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 60_000_000)
                guard let self, !Task.isCancelled else { return }
                _ = try? self.capa.dispatcherQueue?.tryEnqueue { [weak self] in self?.pasoAutodesplazamiento() }
            }
        }
    }

    private func pasoAutodesplazamiento() {
        let paso = pasoBorde()
        guard arrastrando, paso != 0, let ultimoPunto else {
            pararAutodesplazamiento()
            return
        }
        alAutodesplazar?(paso)
        seguir(hasta: ultimoPunto)
    }

    private func pararAutodesplazamiento() {
        autodesplazamiento?.cancel()
        autodesplazamiento = nil
    }

    // MARK: - celdas

    private func seguir(hasta punto: Point) {
        if let porClics, let aqui = alcance(porClics.veces, en: punto, alPulsar: false) {
            (desde, hasta) = WordSelection.extend(porClics.elegido, to: aqui)
        } else {
            hasta = celda(en: punto)
        }
        pintar()
    }

    /// Lo que elige un doble clic, la palabra, y uno triple, la línea (también lo que sigue en la fila de abajo), como en el
    /// Mac: lo mira SwiftTerm y, para la palabra, manda `WordSelection` con los separadores de Ajustes.
    private func alcance(_ veces: Int, en punto: Point, alPulsar: Bool) -> WordSelection.Span? {
        guard let tab else { return nil }
        let terminal = tab.terminal, recorte = terminal.buffer.totalLinesTrimmed
        let fila = min(max(0, Int((Double(punto.y) / altoCelda).rounded(.down))), terminal.rows - 1)
        let columna = min(max(0, Int((Double(punto.x) / anchoCelda).rounded(.down))), terminal.cols - 1)
        let absoluta = tab.primeraFilaAbsoluta + fila
        let suya = terminal.terminalLock.withLock { () -> (Position, Position, String) in
            let aqui = Position(col: columna, row: absoluta - recorte), seleccion = SelectionService(terminal: terminal, exclusiveEnd: true)
            if veces == 2 { seleccion.selectWordOrExpression(at: aqui, in: terminal.buffer) } else { seleccion.select(row: aqui.row) }
            return (seleccion.start, seleccion.end, alPulsar ? seleccion.getSelectedText() : "")
        }
        if veces == 2, let palabra = WordSelection.columns(at: columna, in: tab.filaConAnchos(fila), cols: terminal.cols,
                                                           separators: separadores, chosen: suya.2) {
            return ((absoluta, palabra.lowerBound), (absoluta, palabra.upperBound))
        }
        return ((suya.0.row + recorte, suya.0.col), (suya.1.row + recorte, suya.1.col))
    }

    /// La celda bajo `punto`, con su fila absoluta (fuera del terminal, la primera o la última fila de pantalla).
    private func celda(en punto: Point) -> (row: Int, col: Int)? {
        guard let tab else { return nil }
        let y = Int((Double(punto.y) / altoCelda).rounded(.down))
        let x = Double(punto.x) / anchoCelda
        let col = Int(rectangular ? x.rounded(.down) : x.rounded())
        let limite = tab.terminal.cols - (rectangular ? 1 : 0)
        return (tab.primeraFilaAbsoluta + min(max(0, y), tab.terminal.rows - 1), min(max(0, col), limite))
    }
}
