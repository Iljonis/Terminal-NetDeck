import NetDeckCore
import struct WindowsFoundation.Rect
import WinUI

/// La marca de la app como en el Mac: el nombre en una línea (`Brand`) y el rótulo de píxeles (`PixelBanner`).
/// // no verificado en Windows
extension EstiloMac {
    /// `Brand`: en neón, «▚ NETDECK // TERMINAL»; en los demás, el icono y «NetDeck Terminal».
    func marca() -> StackPanel {
        func pieza(_ texto: String, _ tamano: Double, _ peso: UInt16, _ color: SolidColorBrush, espacio: Double = 0) -> TextBlock {
            let t = Self.letra(texto, tamano: tamano, peso: peso, color: color)
            t.characterSpacing = espaciado(tamano, espacio)
            return t
        }
        let fila: StackPanel
        if tema.style == .neon {
            fila = enLinea([pieza("▚", 15, 900, acento2), pieza(L("NETDECK"), 16, 800, acento, espacio: 3),
                            pieza("//", 11, 400, apagado), pieza(L("TERMINAL"), 10, 700, acento2, espacio: 2.5)], separacion: 6)
        } else {
            fila = enLinea([Self.icono(Glifo.terminal, tamano: 15, color: acento), pieza(L("NetDeck"), 15, 700, texto),
                            pieza(L("Terminal"), 13, 400, apagado)], separacion: 7)
        }
        fila.isHitTestVisible = false
        return fila
    }

    /// El rótulo de píxeles (`Banner.grid`, 5×5), con el leve desfase cromático del Mac.
    func rotulo(_ texto: String, celda: Double = 11) -> Canvas {
        let malla = Banner.grid(texto)
        let lienzo = Canvas()
        lienzo.width = Double(malla.first?.count ?? 0) * celda + 3
        lienzo.height = 5 * celda
        func pixeles(_ dx: Double) -> WinUI.Path {
            let grupo = GeometryGroup()
            grupo.fillRule = .nonzero
            for (y, fila) in malla.enumerated() {
                for (x, encendido) in fila.enumerated() where encendido {
                    let r = RectangleGeometry()
                    r.rect = Rect(x: Float(Double(x) * celda + dx), y: Float(Double(y) * celda),
                                  width: Float(celda - 2), height: Float(celda - 2))
                    grupo.children.append(r)
                }
            }
            let dibujo = WinUI.Path()
            dibujo.data = grupo
            return dibujo
        }
        // (el brillo del Mac, sombra de radio 12: cada aro es un trazo redondeado alrededor de todos los píxeles; de 3 en
        // 3 px, que cada uno repite la malla entera)
        for aro in NeonGlow.rings(radius: halo(12), opacity: 0.75, step: 3) {
            let dibujo = pixeles(0)
            dibujo.stroke = Self.pincel(tema.accent, alfa: aro.alpha)
            dibujo.strokeThickness = 2 * (aro.inner + aro.width)
            dibujo.strokeLineJoin = .round
            lienzo.children.append(dibujo)
        }
        for (pincel, dx) in [(Self.pincel(tema.accent2, alfa: 0.55), -3.0), (acento, 0.0)] {
            let dibujo = pixeles(dx)
            dibujo.fill = pincel
            lienzo.children.append(dibujo)
        }
        AutomationProperties.setName(lienzo, texto)
        return lienzo
    }
}
