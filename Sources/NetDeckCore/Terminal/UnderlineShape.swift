import Foundation

/// El subrayado con la forma que le da SwiftTerm en el Mac (`drawRunAttributes`). Fuera de Apple, SwiftTerm sólo da el
/// estilo: la usa la vista de Windows. Los valores son los de SGR 4:n y los de su `UnderlineStyle`.
public enum UnderlineShape: Int, Sendable {
    case single = 1, double, curly, dotted, dashed

    /// El grosor a píxeles enteros de la pantalla, y al menos uno. `font`: el que pide la letra, ya a su tamaño.
    public static func thickness(font: Double, scale: Double) -> Double { max((font * scale).rounded(), 1) / scale }

    /// Las líneas de `cells` celdas seguidas de ancho `width`, con «y» hacia abajo desde el centro de la raya sencilla. Los
    /// trazos y la onda empiezan de nuevo en cada celda, como en el Mac. Los puntos van con los extremos redondos.
    public func lines(cells: Int, width: Double, thickness: Double) -> [[CGPoint]] {
        func straight(_ from: Double, _ to: Double, y: Double = 0) -> [CGPoint] { [CGPoint(x: from, y: y), CGPoint(x: to, y: y)] }
        let unit = max(thickness, 1)
        func dashes(_ on: Double, _ off: Double) -> [[CGPoint]] {
            (0..<cells).flatMap { cell -> [[CGPoint]] in
                let start = Double(cell) * width
                return stride(from: 0, to: width, by: on + off).map { straight(start + $0, start + min($0 + on, width)) }
            }
        }
        let all = Double(cells) * width
        switch self {
        case .single: return [straight(0, all)]
        case .double: return [straight(0, all), straight(0, all, y: thickness + 1)]
        case .dotted: return dashes(unit, unit * 2)
        case .dashed: return dashes(unit * 2, unit * 2)
        case .curly:
            // (cuatro pasos por onda; el último punto, en el borde: si no, quedaría un hueco hasta la celda siguiente)
            let xs = Array(stride(from: 0, to: width, by: unit)) + [width]
            return (0..<cells).map { cell in
                xs.map { CGPoint(x: Double(cell) * width + $0, y: -unit * sin($0 / unit * .pi / 2)) }
            }
        }
    }
}
