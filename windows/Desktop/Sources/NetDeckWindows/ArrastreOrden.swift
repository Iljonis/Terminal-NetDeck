import Foundation
import NetDeckCore
import struct WindowsFoundation.Point
import WinUI

/// Reordenar arrastrando (el `.reorderable` del Mac): los botones de la barra y, en el editor, botones y categorías.
/// Button se queda con los eventos del puntero (lo mismo que en las pestañas), así que el ratón se sondea: cada vuelta de
/// `sondearArrastre` de la ventana llama a `sondear` con el punto en la ventana y el estado del botón izquierdo.
/// El autor, el 09-12: «tanto botones del editor y categorias como en la barra no se pueden mover».
final class ArrastreOrden {
    /// Lo que se puede arrastrar ahora, con su clave (sólo lo que está en pantalla: lo oculto mide 0 y no se toca).
    var elementos: () -> [(vista: FrameworkElement, clave: AnyHashable)] = { [] }
    /// Dónde se ven, si se desplazan: lo que ha quedado fuera, debajo de otra cosa, no se toca.
    var zona: () -> FrameworkElement? = { nil }
    /// `desde` se ha soltado sobre `sobre` (dos claves distintas).
    var alSoltar: ((_ desde: AnyHashable, _ sobre: AnyHashable) -> Void)?
    /// Si el arrastre sigue al ratón en horizontal (la barra) o en vertical (la lista del editor).
    let horizontal: Bool

    private var pulsado: (clave: AnyHashable, vista: FrameworkElement, x: Double, y: Double)?
    private var movimiento: TranslateTransform?
    private var destino: FrameworkElement?
    private var finArrastre = Date.distantPast

    init(horizontal: Bool) { self.horizontal = horizontal }

    /// El clic que llega al soltar un arrastre no es un clic: quien atiende el clic del botón lo pregunta antes. (Windows
    /// entrega el clic antes de que el sondeo vea el botón suelto: mientras se arrastra también cuenta.)
    var acabaDeArrastrar: Bool { movimiento != nil || Date().timeIntervalSince(finArrastre) < 0.4 }

    func sondear(punto: (x: Double, y: Double)?, abajo: Bool, acabaDePulsar: Bool) {
        guard abajo else { soltar(punto); return }
        if acabaDePulsar {
            pulsado = punto.flatMap { p in elemento(en: p).map { ($0.clave, $0.vista, p.x, p.y) } }
            return
        }
        guard let inicio = pulsado, let p = punto else { return }
        if movimiento == nil {
            guard hypot(p.x - inicio.x, p.y - inicio.y) >= 6 else { return }
            let t = TranslateTransform()
            inicio.vista.renderTransform = t
            inicio.vista.opacity = 0.8
            Canvas.setZIndex(inicio.vista, 10)
            movimiento = t
        }
        if horizontal { movimiento?.x = p.x - inicio.x } else { movimiento?.y = p.y - inicio.y }
        let objetivo = elemento(en: p, sin: inicio.clave)?.vista
        if objetivo !== destino {
            destino?.opacity = 1
            destino = objetivo
            destino?.opacity = 0.45
        }
    }

    private func soltar(_ punto: (x: Double, y: Double)?) {
        defer {
            pulsado = nil
            movimiento = nil
            destino?.opacity = 1
            destino = nil
        }
        guard let inicio = pulsado, movimiento != nil else { return }
        inicio.vista.renderTransform = nil
        inicio.vista.opacity = 1
        Canvas.setZIndex(inicio.vista, 0)
        finArrastre = Date()
        if let p = punto, let sobre = elemento(en: p, sin: inicio.clave) { alSoltar?(inicio.clave, sobre.clave) }
    }

    /// El elemento bajo el punto; en la barra basta con estar cerca de su altura (el ratón se sale un poco al arrastrar).
    private func elemento(en p: (x: Double, y: Double), sin excluida: AnyHashable? = nil)
        -> (vista: FrameworkElement, clave: AnyHashable)? {
        if let zona = zona(), !dentro(p, de: zona) { return nil }
        return elementos().first { $0.clave != excluida && dentro(p, de: $0.vista, margen: horizontal ? 8 : 0) }
    }

    private func dentro(_ p: (x: Double, y: Double), de vista: FrameworkElement, margen: Double = 0) -> Bool {
        let ancho = vista.actualWidth, alto = vista.actualHeight
        guard ancho > 0, alto > 0,
              let o = try? vista.transformToVisual(nil)?.transformPoint(Point(x: 0, y: 0)) else { return false }
        let x = Double(o.x), y = Double(o.y)
        return p.x >= x && p.x < x + ancho && p.y >= y - margen && p.y < y + alto + margen
    }
}
