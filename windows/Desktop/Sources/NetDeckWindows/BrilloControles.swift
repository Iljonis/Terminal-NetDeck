import Foundation
import NetDeckCore
import struct UWP.Color
import WinAppSDK
import struct WindowsFoundation.Point
import struct WindowsFoundation.Rect
import struct WindowsFoundation.TimeSpan
import WinUI

/// El brillo de neón de los controles de una hoja, con las sombras del Mac (`ThemedButtonStyle`, `NeonLabel`,
/// `ThemedSwitchStyle`, `ThemedCheckboxStyle`, `ThemedTextFieldStyle` y `ThemedSegmented`): el botón principal, los
/// demás con el ratón encima, los interruptores, casillas y segmentos elegidos y el campo con foco. Es una capa encima
/// de `raiz` que no recibe el ratón: así ningún panel tiene que envolver sus controles. // no verificado en Windows
///
/// shortcut: recorre el árbol visual 10 veces por segundo mientras la hoja está a la vista; si pesa en un panel grande,
/// pasar a los eventos de foco, ratón y cambio de cada control.
final class BrilloControles {
    /// Nombres con los que se marcan los botones que brillan (por el color no vale: en algunos temas la fila elegida de una
    /// lista va del mismo acento y en el Mac no brilla).
    static let segmento = "NetDeck.segmento", principal = "NetDeck.principal"

    let capa = Canvas()
    private let raiz: FrameworkElement
    private let visible: FrameworkElement
    private let estilo: () -> EstiloMac?
    private var reloj: DispatcherQueueTimer?
    /// En la demo, cuánto ha tardado el peor recorrido, junto a sus capturas.
    private static let medida = ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"]
        .map { URL(fileURLWithPath: $0 + ".brillo.txt") }
    private var peor = 0.0
    private var pintado = ""

    private struct Luz {
        let x, y, ancho, alto: Double
        let corte: Rect                                    // (lo que dejan ver los desplazamientos, desde x, y)
        let color: Color
        let opacidad, radio, esquinas: Double
    }

    init(_ raiz: FrameworkElement, mientras visible: FrameworkElement, estilo: @escaping () -> EstiloMac?) {
        self.raiz = raiz
        self.visible = visible
        self.estilo = estilo
        capa.isHitTestVisible = false
        // (el reloj de la propia interfaz: con un bucle en otro hilo que la despertaba 10 veces por segundo, lo que se
        // tecleaba llegaba tarde y caía en el campo siguiente, run 50654572654)
        reloj = try? capa.dispatcherQueue?.createTimer()
        reloj?.interval = TimeSpan(duration: 1_000_000)          // (100 ms, en pasos de 100 ns)
        _ = reloj?.tick.addHandler { [weak self] _, _ in self?.pintar() }
        _ = try? reloj?.start()
    }

    private func pintar() {
        var luces: [Luz] = []
        if visible.visibility == .visible, let e = estilo(), e.brilla {
            let antes = Date()
            recorrer(raiz, e, ventana: nil, en: &luces)
            let tarda = Date().timeIntervalSince(antes) * 1000
            if let medida = Self.medida, tarda > peor {
                peor = tarda
                try? "\(Int(tarda.rounded())) ms, \(luces.count) luces".write(to: medida, atomically: true, encoding: .utf8)
            }
        }
        let firma = luces.map { (l: Luz) -> String in
            let sitio = "\(l.x) \(l.y) \(l.ancho) \(l.alto) \(l.color) \(l.opacidad)"
            return sitio + " \(l.corte.x) \(l.corte.y) \(l.corte.width) \(l.corte.height)"
        }.joined(separator: ";")
        guard firma != pintado, let e = estilo() else { return }
        pintado = firma
        capa.children.clear()
        for luz in luces {
            let hueco = Border()
            let halo = Halo(envolviendo: hueco)
            halo.vista.width = luz.ancho
            halo.vista.height = luz.alto
            let recorte = RectangleGeometry()
            recorte.rect = luz.corte
            halo.vista.clip = recorte
            e.halo(para: halo, color: luz.color, opacidad: luz.opacidad, radio: luz.radio, esquinas: luz.esquinas)
            Canvas.setLeft(halo.vista, luz.x)
            Canvas.setTop(halo.vista, luz.y)
            capa.children.append(halo.vista)
        }
    }

    /// `ventana`: el rectángulo (en la capa) que dejan ver los `ScrollViewer` de encima; nil, sin recorte.
    private func recorrer(_ elemento: DependencyObject, _ e: EstiloMac, ventana: Rect?, en luces: inout [Luz]) {
        var ventana = ventana
        if let f = elemento as? FrameworkElement {
            if f.visibility == .collapsed || f.opacity == 0 { return }
            if let lista = f as? ScrollViewer, let marco = rectangulo(lista) {
                ventana = ventana.map { cruce($0, marco) } ?? marco
            }
        }
        let acento = e.acento.color
        if let s = elemento as? ToggleSwitch {
            if s.isOn, s.isEnabled, let pista = parte("OuterBorder", de: s) {
                anotar(pista, acento, 0.6, 5, esquinas: pista.actualHeight / 2, ventana, &luces)
            }
            return
        }
        if let c = elemento as? CheckBox {
            if c.isChecked == true, c.isEnabled, let caja = parte("NormalRectangle", de: c) {
                anotar(caja, acento, 0.5, 4, esquinas: 3, ventana, &luces)
            }
            return
        }
        if elemento is TextBox || elemento is PasswordBox, let campo = elemento as? Control {
            if campo.focusState != .unfocused {
                anotar(parte("BorderElement", de: campo) ?? campo, acento, 0.35, 4, esquinas: 5, ventana, &luces)
            }
            return
        }
        if let b = elemento as? Button {
            if !b.isEnabled { return }
            if b.name == Self.segmento {
                anotar(b, acento, 0.5, 4, esquinas: 5, ventana, &luces)
            } else if b.name == Self.principal {
                anotar(b, acento, 0.55, 6, esquinas: 5, ventana, &luces)
            } else if b.borderThickness.left > 0, b.isPointerOver {
                let color = (b.borderBrush as? SolidColorBrush)?.color ?? acento
                anotar(b, Color(a: 255, r: color.r, g: color.g, b: color.b), 0.45, 5, esquinas: 5, ventana, &luces)
            }
            return
        }
        let hijos = VisualTreeHelper.getChildrenCount(elemento)
        guard hijos > 0 else { return }
        for i in 0..<hijos {
            if let hijo = VisualTreeHelper.getChild(elemento, i) { recorrer(hijo, e, ventana: ventana, en: &luces) }
        }
    }

    private func anotar(_ f: FrameworkElement, _ color: Color, _ opacidad: Double, _ radio: Double, esquinas: Double,
                        _ ventana: Rect?, _ luces: inout [Luz]) {
        guard let r = rectangulo(f), r.width > 0, r.height > 0 else { return }
        let alcance = NeonGlow.extent(radio)
        let todo = Rect(x: Float(Double(r.x) - alcance), y: Float(Double(r.y) - alcance),
                        width: Float(Double(r.width) + 2 * alcance), height: Float(Double(r.height) + 2 * alcance))
        let visto = ventana.map { cruce($0, todo) } ?? todo
        guard visto.width > 0, visto.height > 0 else { return }
        luces.append(Luz(x: Double(r.x), y: Double(r.y), ancho: Double(r.width), alto: Double(r.height),
                         corte: Rect(x: visto.x - r.x, y: visto.y - r.y, width: visto.width, height: visto.height),
                         color: color, opacidad: opacidad, radio: radio, esquinas: esquinas))
    }

    private func rectangulo(_ f: FrameworkElement) -> Rect? {
        guard let o = try? f.transformToVisual(capa)?.transformPoint(Point(x: 0, y: 0)) else { return nil }
        return Rect(x: o.x, y: o.y, width: Float(f.actualWidth), height: Float(f.actualHeight))
    }

    private func cruce(_ a: Rect, _ b: Rect) -> Rect {
        let x = max(a.x, b.x), y = max(a.y, b.y)
        return Rect(x: x, y: y, width: max(0, min(a.x + a.width, b.x + b.width) - x),
                    height: max(0, min(a.y + a.height, b.y + b.height) - y))
    }

    /// La pieza `nombre` de la plantilla de un control.
    private func parte(_ nombre: String, de elemento: DependencyObject) -> FrameworkElement? {
        if let f = elemento as? FrameworkElement, f.name == nombre { return f }
        let hijos = VisualTreeHelper.getChildrenCount(elemento)
        guard hijos > 0 else { return nil }
        for i in 0..<hijos {
            if let hijo = VisualTreeHelper.getChild(elemento, i), let f = parte(nombre, de: hijo) { return f }
        }
        return nil
    }
}
