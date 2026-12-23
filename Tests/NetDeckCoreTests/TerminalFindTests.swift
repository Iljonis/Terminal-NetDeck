import Foundation
import NetDeckCore
import Testing

@Suite struct TerminalFindTests {
    /// Filas de 10 columnas; las que empiezan por «+» continúan la de arriba.
    private func busca(_ f: TerminalFind, _ filas: [String], desde: TerminalFind.Span? = nil, atras: Bool = false,
                       otra: Bool = true, anchos: [Int: [Int]] = [:]) -> [Int]? {
        f.find(in: 5..<(5 + filas.count), cols: 10, from: desde, backward: atras, again: otra) { r in
            let t = filas[r - 5]
            return t.hasPrefix("+") ? (String(t.dropFirst()), true) : (t, false)
        } widths: { anchos[$0] ?? Array(repeating: 1, count: 10) }.map { [$0.from.row, $0.from.col, $0.to.row, $0.to.col] }
    }

    private func f(_ term: String, regex: Bool = false, mayusculas: Bool = false, palabra: Bool = false) -> TerminalFind {
        var f = TerminalFind()
        (f.term, f.isRegex, f.caseSensitive, f.wholeWord) = (term, regex, mayusculas, palabra)
        return f
    }

    @Test func siguienteYAnteriorDanLaVuelta() {
        let filas = ["up up", "nada", "UP"]
        #expect(busca(f("up"), filas) == [5, 0, 5, 2])
        #expect(busca(f("up"), filas, desde: ((5, 0), (5, 2))) == [5, 3, 5, 5])
        #expect(busca(f("up"), filas, desde: ((5, 0), (5, 2)), otra: false) == [5, 0, 5, 2])
        #expect(busca(f("up"), filas, desde: ((5, 3), (5, 5))) == [7, 0, 7, 2])
        #expect(busca(f("up"), filas, desde: ((7, 0), (7, 2))) == [5, 0, 5, 2])
        #expect(busca(f("up"), filas, desde: ((5, 0), (5, 2)), atras: true) == [7, 0, 7, 2])
        #expect(busca(f("up"), filas, desde: ((7, 0), (7, 2)), atras: true) == [5, 3, 5, 5])
        #expect(busca(f("nada"), filas, desde: ((6, 0), (6, 4))) == [6, 0, 6, 4])
        // (lo elegido ya ha salido del historial)
        #expect(busca(f("nada"), filas, desde: ((1, 0), (1, 4))) == [6, 0, 6, 4])
    }

    @Test func opcionesYSinCoincidencias() {
        let filas = ["Gi0/1 Gi0", "gi0"]
        #expect(busca(f("gi0", mayusculas: true), filas) == [6, 0, 6, 3])
        #expect(busca(f("gi", palabra: true), filas) == nil)
        #expect(busca(f("gi0", palabra: true), ["xgi0 gi0"]) == [5, 5, 5, 8])
        #expect(busca(f(#"gi\d/\d"#, regex: true), filas) == [5, 0, 5, 5])
        #expect(busca(f("gi0/1", regex: false), filas) == [5, 0, 5, 5])
        for nada in [f(""), f("(", regex: true), f("x*", regex: true), f("ospf")] { #expect(busca(nada, filas) == nil) }
    }

    @Test func lineaPartidaYCaracteresAnchos() {
        #expect(busca(f("192.0.2.1"), ["peer 192.0", "+.2.1 up"]) == [5, 5, 6, 4])
        // (los espacios del final de la fila no vienen)
        #expect(busca(f("abc   def"), ["1234abc", "+def"]) == [5, 4, 6, 3])
        #expect(busca(f("abcdef"), ["1234567abc", "def"]) == nil)
        #expect(busca(f("up"), ["日本 up"], anchos: [5: [2, 0, 2, 0, 1, 1, 1, 1, 1, 1]]) == [5, 5, 5, 7])
        #expect(busca(f("本"), ["日本 up"], anchos: [5: [2, 0, 2, 0, 1, 1, 1, 1, 1, 1]]) == [5, 2, 5, 4])
    }

    @Test func expresionQueNoAcaba() {
        let empieza = Date()
        _ = busca(f("(a+)+$", regex: true), Array(repeating: String(repeating: "a", count: 40) + "!", count: 50))
        #expect(Date().timeIntervalSince(empieza) < 5)
    }
}
