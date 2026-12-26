import Foundation
import NetDeckCore
import UWP
import struct WindowsFoundation.Point
import WinUI

/// El logo de una sesión (`SessionLogoView` del Mac). Cada `Path` lleva su geometría: WinUI no deja compartirla entre dos.
/// (no verificado en Windows)
enum LogoSesion {
    /// A `lado` px, centrado en un hueco de `ancho` (sin él, sin hueco). Decorativo: el nombre ya se dice.
    static func vista(_ logo: SessionLogo, lado: Double, ancho: Double? = nil, pincel: Brush) -> WinUI.Path {
        let e = lado / 16
        func punto(_ p: CGPoint) -> Point { Point(x: Float(p.x * e), y: Float(p.y * e)) }
        let geometria = PathGeometry()
        geometria.fillRule = .nonzero                            // (de ella dependen los huecos)
        var figura: PathFigure?
        for paso in logo.steps {
            switch paso {
            case .move(let a):
                let nueva = PathFigure()
                nueva.isClosed = true
                nueva.startPoint = punto(a)
                geometria.figures.append(nueva)
                figura = nueva
            case .line(let a):
                let recta = LineSegment()
                recta.point = punto(a)
                figura?.segments.append(recta)
            case .curve(let c1, let c2, let a):
                let curva = BezierSegment()
                curva.point1 = punto(c1)
                curva.point2 = punto(c2)
                curva.point3 = punto(a)
                figura?.segments.append(curva)
            case .close: break                                   // (todas se cierran)
            }
        }
        let dibujo = WinUI.Path()
        dibujo.data = geometria
        dibujo.fill = pincel
        dibujo.stretch = .none
        dibujo.width = lado
        dibujo.height = lado
        dibujo.horizontalAlignment = .center
        dibujo.verticalAlignment = .center
        let hueco = ((ancho ?? lado) - lado) / 2
        dibujo.margin = Thickness(left: hueco, top: 0, right: hueco, bottom: 0)
        AutomationProperties.setAccessibilityView(dibujo, .raw)
        return dibujo
    }
}
