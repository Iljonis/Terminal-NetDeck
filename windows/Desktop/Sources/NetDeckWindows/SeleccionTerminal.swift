import Foundation
import NetDeckCore
import WinSDK
import struct WindowsFoundation.Point
import WinUI

/// La selección con el ratón de una `VistaTerminal`: arrastrar, ⌥ (Alt) + arrastrar en bloque, doble clic para una
/// palabra y triple clic para la fila. La pinta en su propia capa, debajo del texto.
final class SeleccionTerminal {
    /// La capa con las marcas de la selección; la vista la pone entre los fondos y el texto.
    let capa = Canvas()
    weak var tab: PestanaTerminal?
    var copiarAlSeleccionar = false
    /// El color del tema elegido para la selección; sin él, el del estilo de la ventana (`colorTema`).
    var color: RGB? { didSet { if color != oldValue { pintar() } } }
    var colorTema: (() -> RGB?)?
    /// Se llama al pulsar con el botón izquierdo, antes de empezar a seleccionar (activa el panel y le da el foco).
    var alPulsar: (() -> Void)?
    var anchoCelda = 8.25
    var altoCelda = 19.0
    private weak var surface: Border?
    private weak var contenido: UIElement?
    private var desde: (row: Int, col: Int)?
    private var hasta: (row: Int, col: Int)?
    private var arrastrando = false
    private var rectangular = false
    private var clics = ClickCounter()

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
                  let punto = try? args.getCurrentPoint(contenido),
                  punto.properties.isLeftButtonPressed else { return }
            alPulsar?()
            limpiar()
            rectangular = GetKeyState(Int32(VK_MENU)) < 0
            guard let celda = celda(en: punto.position) else { return }
            args.handled = true
            // WinUI no da el número de clics: se cuentan con el tiempo de doble clic del sistema.
            let veces = clics.click(at: Double(GetTickCount64()) / 1000, row: celda.row,
                                    col: Int((Double(punto.position.x) / anchoCelda).rounded(.down)),
                                    interval: Double(GetDoubleClickTime()) / 1000)
            if veces > 1, !rectangular {
                seleccionarPorClics(veces, en: punto.position)
                return
            }
            desde = celda
            hasta = celda
            arrastrando = true
            _ = try? self.surface?.capturePointer(args.pointer)   // (self.: el parámetro haría un ciclo de retención)
        }
        surface.pointerMoved.addHandler { [weak self] _, args in
            guard let self, arrastrando, let args, let contenido = self.contenido,
                  let punto = try? args.getCurrentPoint(contenido) else { return }
            // Si el botón ya no está pulsado es que la suelta se perdió (fuera de la ventana, la captura falló o un
            // repintado se la llevó): se cierra el arrastre en vez de dejar la selección pegada al ratón.
            guard punto.properties.isLeftButtonPressed else {
                terminarArrastre(args.pointer)
                return
            }
            hasta = celda(en: punto.position)
            pintar()
        }
        surface.pointerReleased.addHandler { [weak self] _, args in
            guard let self, arrastrando, let args else { return }
            terminarArrastre(args.pointer)
            args.handled = true
        }
        surface.pointerCaptureLost.addHandler { [weak self] _, _ in self?.terminarArrastre(nil) }
    }

    func limpiar() {
        desde = nil
        hasta = nil
        arrastrando = false
        capa.children.clear()
    }

    func pintar() {
        capa.children.clear()
        guard tieneSeleccion, let desde, let hasta, let tab, let relleno = color ?? colorTema?() else { return }
        let (a, b) = desde <= hasta ? (desde, hasta) : (hasta, desde)
        let bloque = BlockSelection(from: a, to: b)
        let pincel = EstiloMac.pincel(relleno, alfa: 0.7)
        for fila in a.row...b.row {
            let inicio = rectangular ? bloque.cols.lowerBound : (fila == a.row ? a.col : 0)
            let fin = rectangular ? bloque.cols.upperBound + 1 : (fila == b.row ? b.col : tab.terminal.cols)
            guard fin > inicio else { continue }
            let marca = Border()
            marca.width = Double(fin - inicio) * anchoCelda
            marca.height = altoCelda
            marca.background = pincel
            Canvas.setLeft(marca, Double(inicio) * anchoCelda)
            Canvas.setTop(marca, Double(fila) * altoCelda)
            capa.children.append(marca)
        }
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
        if let puntero { try? surface?.releasePointerCapture(puntero) }
        if copiarAlSeleccionar { copiar() }
    }

    /// Doble clic: la palabra (una IP o una interfaz enteras, ver `WordSelection`); triple clic: la fila entera.
    private func seleccionarPorClics(_ veces: Int, en punto: Point) {
        guard let tab else { return }
        let fila = min(max(0, Int((Double(punto.y) / altoCelda).rounded(.down))), tab.terminal.rows - 1)
        let columna = Int((Double(punto.x) / anchoCelda).rounded(.down))
        let rango = veces == 2
            ? WordSelection.columns(at: columna, in: tab.filaConAnchos(fila), cols: tab.terminal.cols)
            : 0..<tab.terminal.cols
        desde = (fila, rango.lowerBound)
        hasta = (fila, rango.upperBound)
        pintar()
        if copiarAlSeleccionar { copiar() }
    }

    private func celda(en punto: Point) -> (row: Int, col: Int)? {
        guard let tab else { return nil }
        let y = Int((Double(punto.y) / altoCelda).rounded(.down))
        let x = Double(punto.x) / anchoCelda
        let col = Int(rectangular ? x.rounded(.down) : x.rounded())
        let limite = tab.terminal.cols - (rectangular ? 1 : 0)
        return (min(max(0, y), tab.terminal.rows - 1), min(max(0, col), limite))
    }
}
