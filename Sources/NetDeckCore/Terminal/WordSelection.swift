import Foundation

/// Doble clic en el terminal: la «palabra» bajo el puntero, hasta un espacio o uno de los separadores que se eligen en
/// Ajustes → Terminal → Ratón. Con los de serie, una IP, una interfaz, una MAC o una ruta salen enteras, sin el punto o los
/// dos puntos que las cierran en una frase.
public enum WordSelection {
    /// Los signos que no van dentro de una IP, una interfaz, una MAC o una ruta.
    public static let defaultSeparators = "!\"#$%&'()*,;<=>?[\\]^`{|}│«»“”‘’"
    /// La clave con la que se guardan los elegidos.
    public static let key = "wordSeparators"
    private static let closing: Set<Character> = [".", ":"]

    private enum Kind { case word, blank, sign }

    /// Columnas `from..<to` (la última no entra, como en el arrastre) de lo que hay bajo `col`: la palabra, los espacios
    /// seguidos o un signo suelto. La fila va como la da SwiftTerm (ver `BlockSelection.text(of:)`); lo que queda a la
    /// derecha del texto cuenta como espacio. Un carácter ancho ocupa sus dos columnas.
    ///
    /// `chosen` es lo que elige ahí SwiftTerm por su cuenta; nil = vale eso: sobre unas comillas o un paréntesis, hasta su
    /// pareja; una URL entera, con sus «?» y «=», si no separan ni «:» ni «/»; y una ruta que sigue en la fila de abajo.
    public static func columns(at col: Int, in row: (text: String, cellWidths: [Int]), cols: Int,
                               separators: String = defaultSeparators, chosen: String = "") -> Range<Int>? {
        guard cols > 0 else { return nil }
        let cells = cells(of: row, cols: cols), separators = Set(separators)
        func kind(_ c: Character?) -> Kind {
            guard let c, !c.isWhitespace else { return .blank }
            return separators.contains(c) ? .sign : .word
        }
        /// La columna donde empieza el carácter que ocupa `column`.
        func start(of column: Int) -> Int {
            var c = column
            while c > 0, cells[c] == nil { c -= 1 }
            return c
        }
        /// La columna siguiente al carácter que empieza en `column`.
        func after(_ column: Int) -> Int {
            var c = column + 1
            while c < cols, cells[c] == nil { c += 1 }
            return c
        }
        let point = start(of: min(max(0, col), cols - 1)), under = kind(cells[point])
        if !chosen.isEmpty {
            let isURL = chosen.contains("://") || chosen.lowercased().hasPrefix("www.")
            if under != .word || (isURL && separators.isDisjoint(with: ":/")) { return nil }
            if !row.text.contains(chosen), chosen.allSatisfy({ kind($0) == .word }) { return nil }
        }
        var to = after(point)
        guard under != .sign else { return point..<to }
        var from = point
        while from > 0 {
            let previous = start(of: from - 1)
            guard kind(cells[previous]) == under else { break }
            from = previous
        }
        while to < cols, kind(cells[to]) == under { to = after(to) }
        if under == .word {
            // (los signos de cierre son estrechos: quitarlos es retroceder una columna)
            while to - 1 > point, let last = cells[to - 1], closing.contains(last) { to -= 1 }
        }
        return from..<to
    }

    /// De un sitio a otro del historial; `from` es el extremo que no se mueve al arrastrar.
    public typealias Span = (from: (row: Int, col: Int), to: (row: Int, col: Int))

    /// Arrastrando tras el doble o el triple clic: de lo elegido con él, siempre entero, a lo que queda bajo el puntero.
    public static func extend(_ first: Span, to other: Span) -> Span {
        if other.from < first.from { return (first.to, other.from) }
        return (first.from, first.to < other.to ? other.to : first.to)
    }

    /// Una celda por columna: el carácter, o nil en la segunda mitad de uno ancho; espacios tras el texto.
    private static func cells(of row: (text: String, cellWidths: [Int]), cols: Int) -> [Character?] {
        var cells = [Character?](repeating: " ", count: cols)
        var c = 0
        for ch in row.text {
            while c < row.cellWidths.count, row.cellWidths[c] == 0 { c += 1 }
            guard c < cols else { break }
            let width = c < row.cellWidths.count ? max(1, row.cellWidths[c]) : 1
            cells[c] = ch
            for extra in 1..<max(1, width) where c + extra < cols { cells[c + extra] = nil }
            c += width
        }
        return cells
    }
}

/// Cuenta los clics seguidos en el terminal (1 = arrastre, 2 = palabra, 3 = línea, y vuelve a empezar) para la app de
/// Windows, donde WinUI no da el número de clics. Un clic sigue la serie si llega antes de `interval` segundos y en la
/// misma fila, a una columna como mucho del anterior.
public struct ClickCounter: Sendable {
    private struct Clic: Sendable { let time: Double, row: Int, col: Int }
    private var anterior: Clic?
    private var cuenta = 0

    public init() {}

    public mutating func click(at time: Double, row: Int, col: Int, interval: Double) -> Int {
        if let anterior, time - anterior.time <= interval, time >= anterior.time,
           anterior.row == row, abs(anterior.col - col) <= 1, cuenta < 3 {
            cuenta += 1
        } else {
            cuenta = 1
        }
        anterior = Clic(time: time, row: row, col: col)
        return cuenta
    }
}
