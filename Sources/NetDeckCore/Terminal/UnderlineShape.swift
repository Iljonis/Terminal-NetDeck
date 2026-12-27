import Foundation

/// El subrayado con la forma que le da SwiftTerm en el Mac (`drawRunAttributes`). Fuera de Apple, SwiftTerm sólo da el
/// estilo: la usa la vista de Windows. Los valores son los de SGR 4:n y los de su `UnderlineStyle`.
public enum UnderlineShape: Int, Sendable {
    case single = 1, double, curly, dotted, dashed

    /// El grosor a píxeles enteros de la pantalla, y al menos uno. `font`: el que pide la letra, ya a su tamaño.
    public static func thickness(font: Double, scale: Double) -> Double { max((font * scale).rounded(), 1) / scale }

    /// Las líneas bajo unas celdas seguidas, dados sus bordes, con «y» hacia abajo desde el centro de la raya sencilla. Los
    /// trazos y la onda empiezan de nuevo en cada celda, como en el Mac. Los puntos van con los extremos redondos.
    public func lines(edges: [Double], thickness: Double) -> [[CGPoint]] {
        guard let first = edges.first, let last = edges.last else { return [] }
        func straight(_ from: Double, _ to: Double, y: Double = 0) -> [CGPoint] { [CGPoint(x: from, y: y), CGPoint(x: to, y: y)] }
        let unit = max(thickness, 1)
        let cells = zip(edges, edges.dropFirst())
        func dashes(_ on: Double, _ off: Double) -> [[CGPoint]] {
            cells.flatMap { start, end in stride(from: start, to: end, by: on + off).map { straight($0, min($0 + on, end)) } }
        }
        switch self {
        case .single: return [straight(first, last)]
        case .double: return [straight(first, last), straight(first, last, y: thickness + 1)]
        case .dotted: return dashes(unit, unit * 2)
        case .dashed: return dashes(unit * 2, unit * 2)
        case .curly:
            // (cuatro pasos por onda; el último punto, en el borde: si no, quedaría un hueco hasta la celda siguiente)
            return cells.map { start, end in
                (Array(stride(from: start, to: end, by: unit)) + [end]).map {
                    CGPoint(x: $0, y: -unit * sin(($0 - start) / unit * .pi / 2))
                }
            }
        }
    }
}
