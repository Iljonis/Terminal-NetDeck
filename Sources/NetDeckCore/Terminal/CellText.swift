/// Cómo cambian los atributos de una celda el color de su texto, con la regla de SwiftTerm en el Mac (`buildAttributes`).
/// Fuera de Apple, SwiftTerm sólo da los atributos y la paleta: la usa la vista de Windows.
public enum CellText {
    /// Con negrita, los colores 0 a 7 salen con los vivos, 8 a 15. Sólo el texto: el fondo no cambia nunca.
    public static func paletteIndex(_ index: Int, bold: Bool) -> Int { bold && index < 8 ? index + 8 : index }

    /// Atenuado (SGR 2): a mitad de camino entre el texto y su fondo.
    public static func dimmed(_ text: RGB, over background: RGB) -> RGB { text.mix(background, 0.5) }
}
