import Foundation
import NetDeckCore
import SwiftTerm

/// Los temas de NetDeckCore aplicados al terminal de Windows: de donde salen, y los colores que usa el terminal.
enum TemasTerminal {
    /// Clave de UserDefaults. Guarda el **id** del tema (estable), no su nombre visible, que puede traducirse; vacio = sin tema.
    static let clave = "ndTemaNombre"

    /// La carpeta «Temas» de la app: junto al exe (el instalador la lleva) o la de NETDECK_TEMAS (desarrollo).
    static var carpeta: URL? {
        let fm = FileManager.default
        if let ruta = ProcessInfo.processInfo.environment["NETDECK_TEMAS"], !ruta.isEmpty, fm.fileExists(atPath: ruta) {
            return URL(fileURLWithPath: ruta, isDirectory: true)
        }
        let exe = URL(fileURLWithPath: CommandLine.arguments.first ?? "").deletingLastPathComponent()
        let junto = exe.appendingPathComponent("Temas", isDirectory: true)
        return fm.fileExists(atPath: junto.path) ? junto : nil
    }

    static func biblioteca() -> ThemeLibrary { ThemeLibrary(appDirectory: carpeta) }

    /// Todos los disponibles, en el orden de NetDeck (siempre esta el original, `Theme.builtIn`).
    static func disponibles() -> [Theme] { biblioteca().all().map(\.theme) }

    static func tema(id: String) -> Theme? { id.isEmpty ? nil : biblioteca().theme(id: id) }
}

/// Un trozo de una linea de la pantalla con un solo color de texto (nil = el de por defecto).
struct SegmentoColor: Equatable {
    var texto: String
    var color: RGB?
    var fondo: RGB?
    var columnas: Int
    var bold = false
    var italic = false
    var subrayado: UnderlineShape?
    /// El del subrayado si no es el del texto (SGR 58).
    var colorRaya: RGB?
    var strike = false
    var parpadea = false
    var encaje = Encaje()

    /// Cómo entra un signo en sus celdas (`LetraTerminal.encaje`): lo que se le hace y de qué letra sale.
    struct Encaje: Equatable {
        var medida = CellText.Fit()
        var glifo = CellText.Glyph.letter
        /// Aunque el texto vaya en negrita: la letra no trae la de ese signo.
        var fina = false
    }

    func mismoEstilo(_ other: Self) -> Bool {
        var otro = other
        (otro.texto, otro.columnas) = (texto, columnas)
        return otro == self
    }
}

/// Los colores de un tema para el terminal: fondo, texto, cursor y los 16 ANSI (todos opacos).
struct PaletaTerminal: Equatable {
    var ansi: [RGB]
    var texto: RGB
    var fondo: RGB
    var cursor: RGB

    init(tema: Theme) {
        let t = tema.solid                       // (sin transparencias: el terminal pinta sobre un fondo liso)
        ansi = t.ansi
        texto = t.text.opaque
        fondo = t.background.opaque
        cursor = t.cursor.opaque
    }

    /// El color de una celda: nil si es el de por defecto. Los 256 son los de la paleta del terminal, como en el Mac:
    /// SwiftTerm saca del tema los 240 que no trae. `negrita`: el del texto de una celda en negrita.
    func color(_ c: Attribute.Color, en terminal: Terminal, negrita: Bool = false) -> RGB? {
        switch c {
        case .defaultColor:
            return nil
        case .defaultInvertedColor:
            return fondo
        case .trueColor(let r, let g, let b):
            return RGB(Double(r), Double(g), Double(b))
        case .ansi256(let code):
            return terminal.paletteColor(index: CellText.paletteIndex(Int(code), bold: negrita)).map {
                RGB(Double($0.red) / 257, Double($0.green) / 257, Double($0.blue) / 257)   // (de 16 bits por canal)
            }
        }
    }

    /// Una celda como la pinta el Mac, con los colores ya según sus atributos (la negrita y el atenuado, en `CellText`).
    func segmento(_ celda: CharData, en terminal: Terminal) -> SegmentoColor {
        let estilo = celda.attribute.style, negrita = estilo.contains(.bold), inverso = estilo.contains(.inverse)
        // (la negrita aviva sólo el texto, que con inverso es el color que venía de fondo)
        let fg = color(celda.attribute.fg, en: terminal, negrita: negrita && !inverso)
        let bg = celda.attribute.bg == .defaultInvertedColor ? nil
            : color(celda.attribute.bg, en: terminal, negrita: negrita && inverso)
        let detras = inverso ? fg ?? texto : bg
        var letra = inverso ? bg ?? fondo : fg
        if estilo.contains(.dim) { letra = CellText.dimmed(letra ?? texto, over: detras ?? fondo) }
        // (oculto: ni letra ni rayas, sólo su hueco y su fondo)
        let oculto = estilo.contains(.invisible), caracter = celda.getCharacter(), ancho = Int(celda.width)
        let raya = estilo.contains(.underline) && !oculto
            ? UnderlineShape(rawValue: Int(celda.attribute.underlineStyle.rawValue)) ?? .single : nil
        return SegmentoColor(
            texto: oculto ? String(repeating: " ", count: ancho) : caracter == "\u{0}" ? " " : String(caracter),
            color: letra, fondo: detras, columnas: ancho, bold: negrita, italic: estilo.contains(.italic),
            subrayado: raya, colorRaya: raya == nil ? nil : celda.attribute.underlineColor.flatMap { color($0, en: terminal) },
            strike: estilo.contains(.crossedOut) && !oculto, parpadea: estilo.contains(.blink) && !oculto)
    }

    /// Los colores de SwiftTerm: de 0 a 255 por canal.
    static func swiftTerm(_ c: RGB) -> SwiftTerm.Color {
        func canal(_ v: Double) -> UInt16 { UInt16(max(0, min(255, v.rounded()))) }
        return SwiftTerm.Color(red8: canal(c.r), green8: canal(c.g), blue8: canal(c.b))
    }
}
