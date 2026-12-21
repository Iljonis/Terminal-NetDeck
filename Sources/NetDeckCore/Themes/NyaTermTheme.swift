import Foundation

/// Los temas de NyaTerm (un .json con «name» y «colors», y dentro los del terminal), pasados a un .tema de la app.
public enum NyaTermTheme {
    public enum ImportError: LocalizedError, Equatable {
        case notATheme

        public var errorDescription: String? { L("no es un tema de NyaTerm (un .json con «name» y «colors»)") }
    }

    /// Con prefijo: un «Grid» de NyaTerm no tapa el de la app, y volver a importarlo sustituye sólo al suyo.
    static let idPrefix = "nyaterm-"
    private static let ansiKeys = ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]

    /// El id y el texto del .tema. Un color que falta o no es #hex se queda fuera: si es obligatorio, lo dice `Theme`.
    static func convert(_ data: Data) throws -> (id: String, tema: String) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = json["name"] as? String, let colors = json["colors"] as? [String: Any] else { throw ImportError.notATheme }
        guard let slug = Theme.fileID(forName: name) else { throw ThemeLibrary.SaveError.badName }
        let terminal = colors["terminal"] as? [String: Any] ?? [:]
        func color(_ v: Any?) -> RGB? { (v as? String).flatMap(RGB.init(hex:)) }
        let background = color(terminal["background"]) ?? color(colors["bgTerminal"]) ?? color(colors["bg"])
        let found: [(String, RGB?)] = [
            ("fondo", background),
            ("texto", color(terminal["foreground"]) ?? color(colors["text"])),
            ("barra", color(colors["bgPanel"])),
            ("panel", color(colors["bgHover"])),
            ("pestaña", color(colors["primary"])),
            ("sobre_pestaña", color(colors["onPrimary"])),
            ("acento", color(colors["accent"])),
            ("acento2", color(terminal["cyan"])),
            ("bien", color(colors["success"])),
            ("mal", color(colors["danger"])),
            ("especial", color(terminal["magenta"])),
            ("apagado", color(colors["textMuted"])),
            ("cursor", color(terminal["cursor"])),
            ("selección", color(terminal["selectionBackground"])),
        ]
        // (opacos: el terminal de la app sólo transparenta los temas de cristal)
        let base = background ?? .black
        var lines = ["# \(name.trimmed) — Importado de NyaTerm", "nombre = \(name.trimmed)", "estilo = fluent",
                     "fuentes = JetBrains Mono, IBM Plex Mono, Fira Code", "fuente_interfaz = sistema"]
        lines += found.compactMap { k, c in c.map { "\(k) = \($0.over(base).temaHex)" } }
        let ansi = (ansiKeys + ansiKeys.map { "bright" + $0.capitalized }).compactMap { color(terminal[$0]) }
        if ansi.count == 16 { lines.append("ansi = " + ansi.map { $0.over(base).temaHex }.joined(separator: ", ")) }
        return (idPrefix + slug, lines.joined(separator: "\n") + "\n")
    }
}
