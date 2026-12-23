/// Lo que cada tema decide de la interfaz además de sus colores, igual en las dos apps: la letra, las esquinas y la
/// separación de los títulos. Cada app lo pasa a los tipos de su plataforma (`ThemeUI`, `EstiloMac`).
extension Theme {
    /// La letra de la interfaz: la del sistema (SF Pro, Segoe UI), la monoespaciada del sistema o una familia instalada.
    public enum InterfaceFont: Equatable, Sendable {
        case system, monospaced
        case family(String)
    }

    /// La del tema: la primera instalada de «fuente_interfaz» («sistema» = la del sistema) o, si no dice ninguna, de las
    /// del terminal; si no hay ninguna, la monoespaciada del sistema.
    public func interfaceFont(isInstalled: (String) -> Bool) -> InterfaceFont {
        for f in uiFonts {
            if f.lowercased() == "sistema" || f == "SF Pro" { return .system }
            if isInstalled(f) { return .family(f) }
        }
        guard uiFonts.isEmpty else { return .system }
        return fonts.first(where: isInstalled).map(InterfaceFont.family) ?? .monospaced
    }

    /// El tema con la letra elegida en Ajustes → Fuentes: «» = la suya, «system» = la monoespaciada del sistema.
    public func interface(font chosen: String) -> Theme {
        guard !chosen.isEmpty else { return self }
        var t = self
        t.uiFonts = []
        t.fonts = chosen == "system" ? [] : [chosen]
        return t
    }

    /// Las esquinas de filas, campos y botones pequeños: nil en neón (chaflán, o las suyas de cada uno).
    public var cornerRadius: Double? {
        switch style {
        case .neon: nil
        case .glass: 10
        case .fluent: 6
        }
    }

    /// La separación entre las letras de los títulos, en puntos (el neón las espacia).
    public var titleTracking: Double { style == .neon ? 2.5 : 0.6 }
}
