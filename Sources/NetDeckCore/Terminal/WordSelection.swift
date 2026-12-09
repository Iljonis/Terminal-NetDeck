import Foundation

/// Doble clic en el terminal: las columnas de la «palabra» bajo el puntero. Pensado para salidas de equipos de red: una
/// IP, una interfaz, una MAC o una ruta salen enteras (letras, dígitos y `. : / - _ @`), sin el punto o los dos puntos
/// que las cierran en una frase. Sobre un hueco se eligen los espacios seguidos; sobre otro signo, sólo ese signo.
/// (En macOS lo hace SwiftTerm; la app de Windows lo pinta con esto.)
public enum WordSelection {
    private static let unen: Set<Character> = [".", ":", "/", "-", "_", "@"]
    private static let cierran: Set<Character> = [".", ":"]

    private enum Clase { case palabra, espacio, signo }

    private static func clase(_ c: Character) -> Clase {
        if c == " " || c == "\t" { return .espacio }
        if c.isLetter || c.isNumber || unen.contains(c) { return .palabra }
        return .signo
    }

    /// Columnas `inicio..<fin` (el fin no entra, como en el arrastre) bajo `col`. La fila va como la da SwiftTerm (ver
    /// `BlockSelection.text(of:)`); lo que queda a la derecha del texto cuenta como espacio. Un carácter ancho ocupa
    /// sus dos columnas.
    public static func columns(at col: Int, in row: (text: String, cellWidths: [Int]), cols: Int) -> Range<Int> {
        guard cols > 0 else { return 0..<0 }
        let celdas = celdas(of: row, cols: cols)
        /// La columna donde empieza el carácter que ocupa `columna`.
        func inicioDe(_ columna: Int) -> Int {
            var d = columna
            while d > 0, celdas[d] == nil { d -= 1 }
            return d
        }
        /// La columna siguiente al carácter que empieza en `columna`.
        func trasCaracter(_ columna: Int) -> Int {
            var f = columna + 1
            while f < cols, celdas[f] == nil { f += 1 }
            return f
        }
        let punto = inicioDe(min(max(0, col), cols - 1))
        let tipo = clase(celdas[punto] ?? " ")
        var fin = trasCaracter(punto)
        guard tipo != .signo else { return punto..<fin }
        var inicio = punto
        while inicio > 0 {
            let previa = inicioDe(inicio - 1)
            guard clase(celdas[previa] ?? " ") == tipo else { break }
            inicio = previa
        }
        while fin < cols, clase(celdas[fin] ?? " ") == tipo {
            fin = trasCaracter(fin)
        }
        if tipo == .palabra {
            // Los signos de cierre son estrechos: quitarlos es retroceder una columna.
            while fin - 1 > punto, let ultimo = celdas[fin - 1], cierran.contains(ultimo) { fin -= 1 }
        }
        return inicio..<fin
    }

    /// Una celda por columna: el carácter, o nil en la segunda mitad de uno ancho; espacios tras el texto.
    private static func celdas(of row: (text: String, cellWidths: [Int]), cols: Int) -> [Character?] {
        var celdas = [Character?](repeating: " ", count: cols)
        var c = 0
        for ch in row.text {
            while c < row.cellWidths.count, row.cellWidths[c] == 0 { c += 1 }
            guard c < cols else { break }
            let ancho = c < row.cellWidths.count ? max(1, row.cellWidths[c]) : 1
            celdas[c] = ch
            for extra in 1..<max(1, ancho) where c + extra < cols { celdas[c + extra] = nil }
            c += ancho
        }
        return celdas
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
