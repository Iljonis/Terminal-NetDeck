/// Cómo se pinta el texto de una celda según sus atributos, con la regla de SwiftTerm en el Mac (`buildAttributes`).
/// Fuera de Apple, SwiftTerm sólo da los atributos y la paleta: la usa la vista de Windows.
public enum CellText {
    /// Con negrita, los colores 0 a 7 salen con los vivos, 8 a 15. Sólo el texto: el fondo no cambia nunca.
    public static func paletteIndex(_ index: Int, bold: Bool) -> Int { bold && index < 8 ? index + 8 : index }

    /// Atenuado (SGR 2): a mitad de camino entre el texto y su fondo.
    public static func dimmed(_ text: RGB, over background: RGB) -> RGB { text.mix(background, 0.5) }

    /// Un signo que el Mac pinta como texto, del color de la línea, aunque Unicode lo cuente entre los emoji (⚠ ✔ ▶): los
    /// que no son de color de serie ni llevan detrás U+FE0F. Desde U+1F300, el Mac sólo los tiene en color.
    public static func isTextSymbol(_ character: Character) -> Bool {
        let scalars = character.unicodeScalars
        guard let first = scalars.first, (0x100..<0x1F300).contains(first.value), first.properties.isEmoji else { return false }
        return !scalars.contains { $0.value == 0xFE0F || $0.properties.isEmojiPresentation }
    }

    /// Lo que se le hace a un signo para que ocupe justo sus celdas: su tamaño (1, el suyo) y el hueco que deja detrás.
    public struct Fit: Equatable, Sendable {
        public var scale = 1.0
        public var gap = 0.0
        public init() {}
    }

    /// `advance`: lo que mide el signo; `slot`, sus celdas. Como `fitFallbackToCell` en el Mac: el que no cabe se reduce y
    /// el que sobra se queda como está, pegado a la izquierda. Los marcos y bloques llenan la celda, para que casen entre sí
    /// (el Mac los dibuja él mismo de borde a borde).
    public static func fit(_ character: Character, advance: Double, slot: Double) -> Fit {
        var fit = Fit()
        guard advance > 0, abs(advance - slot) > 0.05 else { return fit }     // (menos es el redondeo de la medida)
        if advance > slot || (0x2500..<0x25A0).contains(character.unicodeScalars.first?.value ?? 0) {
            fit.scale = slot / advance
        } else {
            fit.gap = slot - advance
        }
        return fit
    }
}
