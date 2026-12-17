import Foundation
import NetDeckCore
import WinSDK
import struct WindowsFoundation.Point
import WinUI

/// La selección con el ratón de una `VistaTerminal`: arrastrar, ⌥ (Alt) + arrastrar en bloque, doble clic para una
/// palabra y triple clic para la fila. La pinta en su propia capa, debajo del texto.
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
            if veces > 1, !rectangular {
                seleccionarPorClics(veces, en: punto.position)
                return
            }
            desde = celda
            hasta = celda
            arrastrando = true
            ultimoPunto = punto.position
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
            ultimoPunto = punto.position
            hasta = celda(en: punto.position)
            pintar()
            vigilarBorde()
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
        hasta = celda(en: ultimoPunto)
        pintar()
    }

    private func pararAutodesplazamiento() {
        autodesplazamiento?.cancel()
        autodesplazamiento = nil
    }

    // MARK: - celdas

    /// Doble clic: la palabra (una IP o una interfaz enteras, ver `WordSelection`); triple clic: la fila entera.
    private func seleccionarPorClics(_ veces: Int, en punto: Point) {
        guard let tab else { return }
        let fila = min(max(0, Int((Double(punto.y) / altoCelda).rounded(.down))), tab.terminal.rows - 1)
        let columna = Int((Double(punto.x) / anchoCelda).rounded(.down))
        let rango = veces == 2
            ? WordSelection.columns(at: columna, in: tab.filaConAnchos(fila), cols: tab.terminal.cols)
            : 0..<tab.terminal.cols
        let absoluta = tab.primeraFilaAbsoluta + fila
        desde = (absoluta, rango.lowerBound)
        hasta = (absoluta, rango.upperBound)
        pintar()
        if copiarAlSeleccionar { copiar() }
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
