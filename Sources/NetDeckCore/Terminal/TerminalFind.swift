import Foundation

/// Buscar en la salida de una pestaña de Windows, con las reglas de la barra de SwiftTerm (la del Mac): sigue desde lo
/// elegido, da la vuelta al llegar al final y una línea partida en varias filas cuenta como una sola.
public struct TerminalFind: Equatable, Sendable {
    public typealias Span = WordSelection.Span

    public var term = ""
    public var isRegex = false
    public var caseSensitive = false
    public var wholeWord = false
    /// Lo que se deja pensar a una expresión regular (sin tope, algunas no acaban nunca).
    static let timeLimit = 1.0

    public init() {}

    /// La coincidencia siguiente (o la anterior) a `current`, lo elegido ahora. Al escribir (`again: false`) vale también
    /// la que empieza en el mismo sitio. `row`: el texto de una fila y si continúa la de arriba; `widths`: el ancho de cada
    /// celda, como en `BlockSelection.text(of:)`.
    public func find(in rows: Range<Int>, cols: Int, from current: Span?, backward: Bool = false, again: Bool = true,
                     row: (Int) -> (text: String, wrapped: Bool), widths: (Int) -> [Int]) -> Span? {
        guard !rows.isEmpty, let regex else { return nil }
        let deadline = isRegex ? Date().addingTimeInterval(Self.timeLimit) : .distantFuture

        /// La línea entera de la que forma parte la fila `r`.
        func line(at r: Int) -> (rows: Range<Int>, texts: [String]) {
            var first = r
            while first > rows.lowerBound, row(first).wrapped { first -= 1 }
            var texts = [row(first).text], end = first + 1
            while end < rows.upperBound, case let next = row(end), next.wrapped {
                texts.append(next.text)
                end += 1
            }
            return (first..<end, texts)
        }
        func spans(_ line: (rows: Range<Int>, texts: [String])) -> [Span] {
            var texts = line.texts
            for i in texts.indices.dropLast() {                     // (a cada fila le faltan los espacios del final)
                let used = Self.columns(of: texts[i], widths(line.rows.lowerBound + i)).last ?? 0
                texts[i] += String(repeating: " ", count: max(0, cols - used))
            }
            let found = matches(regex, in: texts.joined(), until: deadline)
            guard !found.isEmpty else { return [] }
            // (dónde empieza y dónde acaba cada unidad UTF-16)
            var starts: [(row: Int, col: Int)] = [], ends: [(row: Int, col: Int)] = []
            for (i, text) in texts.enumerated() {
                let r = line.rows.lowerBound + i, edges = Self.columns(of: text, widths(r))
                for (n, ch) in text.enumerated() {
                    for _ in ch.utf16 {
                        starts.append((r, edges[n]))
                        ends.append((r, edges[n + 1]))
                    }
                }
            }
            return found.map { (starts[$0.lowerBound], ends[$0.upperBound - 1]) }
        }

        // (desde dónde vale: sin nada elegido, desde el principio o, hacia atrás, desde el final)
        let limit: (row: Int, col: Int)
        if let current {
            limit = backward || !again ? (current.from < current.to ? current.from : current.to) : (current.from < current.to ? current.to : current.from)
        } else {
            limit = backward ? (rows.upperBound, 0) : (rows.lowerBound, 0)
        }
        let here = min(max(limit.row, rows.lowerBound), rows.upperBound - 1)
        let mine = line(at: here), own = spans(mine)
        if backward {
            if let hit = own.last(where: { $0.from < limit }) { return hit }
        } else if let hit = own.first(where: { $0.from >= limit }) {
            return hit
        }

        // (las demás líneas, dando la vuelta, y al final otra vez la suya entera)
        var r = backward ? mine.rows.lowerBound - 1 : mine.rows.upperBound, turned = false
        while Date() < deadline {
            if !rows.contains(r) {
                if turned { break }
                turned = true
                r = backward ? rows.upperBound - 1 : rows.lowerBound
            }
            if turned, mine.rows.contains(r) { break }
            let next = line(at: r), found = spans(next)
            if let hit = backward ? found.last : found.first { return hit }
            r = backward ? next.rows.lowerBound - 1 : next.rows.upperBound
        }
        return backward ? own.last : own.first
    }

    private var regex: NSRegularExpression? {
        guard !term.isEmpty else { return nil }
        let body = isRegex ? "(?:\(term))" : NSRegularExpression.escapedPattern(for: term)
        let pattern = wholeWord ? #"(?<![\p{L}\p{M}\p{N}_])"# + body + #"(?![\p{L}\p{M}\p{N}_])"# : body
        return try? NSRegularExpression(pattern: pattern, options: caseSensitive ? [] : .caseInsensitive)
    }

    private func matches(_ regex: NSRegularExpression, in text: String, until deadline: Date) -> [Range<Int>] {
        var out: [Range<Int>] = []
        regex.enumerateMatches(in: text, options: isRegex ? .reportProgress : [], range: NSRange(text.startIndex..., in: text)) { match, _, stop in
            if let match {
                if let range = Range(match.range), !range.isEmpty { out.append(range) }
            } else if Date() >= deadline {
                stop.pointee = true
            }
        }
        return out
    }

    /// La columna donde empieza cada carácter y, al final, aquella donde acaba el último.
    private static func columns(of text: String, _ widths: [Int]) -> [Int] {
        var out: [Int] = [], col = 0
        for _ in text {
            while col < widths.count, widths[col] == 0 { col += 1 }
            out.append(col)
            col += col < widths.count ? max(1, widths[col]) : 1
        }
        return out + [col]
    }
}
