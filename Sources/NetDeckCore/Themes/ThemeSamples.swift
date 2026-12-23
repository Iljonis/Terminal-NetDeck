import Foundation

// Ajustes → Temas y Fuentes, lo mismo en las dos apps: lo que enseña la tarjeta de un tema, el aviso de un color que se lee
// mal y lo que se puede elegir de letra.

extension Theme {
    /// Las líneas de la tarjeta de la galería: un prompt y su salida, cada trozo con su color.
    public static var cardSample: [[(text: String, color: KeyPath<Theme, RGB>)]] {
        [[("admin", \.accent2), ("@", \.dim), ("core-01", \.accent), ("> ", \.bad), ("show int", \.text)],
         [("xe-0/0/1 ", \.accent), ("up ", \.good), ("192.0.2.1 ", \.accent2), ("down", \.bad)]]
    }

    /// Lo que se puede poner en el terminal: la del tema (vacía), la elegida si no está en `families` y todas ellas.
    public func terminalFontOptions(_ chosen: String, families: [String], isInstalled: (String) -> Bool) -> FormOptions<String> {
        let own = fonts.first(where: isInstalled) ?? L("monoespaciada del sistema")
        return [("", L("Automática: la del tema (\(own))"))] + Self.fontOptions(chosen, families, isInstalled)
    }

    /// Lo que se puede poner en la interfaz: además, la monoespaciada del sistema («system»).
    public func interfaceFontOptions(_ chosen: String, families: [String], isInstalled: (String) -> Bool) -> FormOptions<String> {
        let own = switch interfaceFont(isInstalled: isInstalled) {
        case .system: L("letra del sistema")
        case .monospaced: L("monoespaciada del sistema")
        case .family(let family): family
        }
        return [("", L("La del tema (\(own))")), ("system", L("Monoespaciada del sistema"))]
            + Self.fontOptions(chosen == "system" ? "" : chosen, families, isInstalled)
    }

    private static func fontOptions(_ chosen: String, _ families: [String], _ isInstalled: (String) -> Bool) -> FormOptions<String> {
        (chosen.isEmpty || families.contains(chosen) ? families : [chosen] + families)
            .map { ($0, isInstalled($0) ? $0 : L("\($0) (no instalada)")) }
    }

    /// Falta la letra del terminal que se pide: cuál y lo que se dice; nil si es la que sale.
    public func missingTerminalFont(_ chosen: String, isInstalled: (String) -> Bool) -> (family: String, note: String)? {
        let family = terminalFamily(chosen, isInstalled: isInstalled)
        guard let wanted = family.wanted, wanted != family.used else { return nil }
        return (wanted, L("«\(wanted)» no está instalada: se usa \(family.used ?? L("la monoespaciada del sistema"))"))
    }
}

extension ThemeOverrides.ContrastWarning {
    public var message: String {
        func n(_ v: Double) -> String { String(format: "%.1f", locale: .current, v) }
        return L("Se lee mal: contraste \(n(ratio)):1 (mínimo \(n(minimum)):1)")
    }
}
