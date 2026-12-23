import Foundation

// Ajustes → Resaltado, lo mismo en Mac y Windows: qué archivo de reglas se usa, sus colores, guardar, restaurar y
// añadir las de serie, y las operaciones de la lista y del editor de reglas. Las dos interfaces sólo lo pintan.

/// De dónde salen las reglas (clave «highlightSource», con estos valores en las dos apps).
public enum HighlightSource: String, CaseIterable, Sendable {
    case auto, netdeck, app, custom

    public static let key = "highlightSource"

    /// El texto del selector «Reglas» (el autor, el 09-12: «Automático, Reglas incluidas, Las de la app, Personalizadas»
    /// no decían qué era cada una).
    public var label: String {
        switch self {
        case .auto: L("Automático (recomendado)")
        case .netdeck: L("Las de un chromaterm.yml")
        case .app: L("Sólo las de serie de NetDeck")
        case .custom: L("Sólo las mías")
        }
    }

    /// Qué hace cada opción, para la nota bajo el selector.
    public var explanation: String {
        switch self {
        case .auto: L("Usa las tuyas si has cambiado alguna aquí; si no, las de un chromaterm.yml si lo tienes; y si no, las de serie. Es lo que conviene casi siempre.")
        case .netdeck: L("Las del archivo chromaterm.yml de la carpeta de NetDeck, por si ya usabas ChromaTerm y quieres sus mismas reglas.")
        case .app: L("Las que trae la app, sin tus cambios. Útil para comparar o para volver a empezar.")
        case .custom: L("Las que has añadido o cambiado aquí (se guardan en resaltado.yml).")
        }
    }
}

/// Claves de Ajustes del resaltado que comparten las dos apps (UserDefaults).
public enum HighlightKeys {
    /// Reglas apagadas (por su descripción).
    public static let disabled = "highlightDisabled"
    /// Reglas de serie quitadas o renombradas de las propias: «Añadir las nuevas de serie» ya no las ofrece.
    public static let dismissed = "highlightDismissed"
    /// Colores del resaltado elegidos a mano, por tema (id → nombre del color → «#rrggbb»).
    public static let colors = "highlightColors"
    /// Con los colores del tema (true) o la paleta del propio archivo de reglas.
    public static let themeColors = "highlightThemeColors"
}

/// Los tres archivos de reglas y cuál toca.
public struct HighlightFiles: Sendable {
    /// El personalizado, el que escribe Ajustes → Resaltado.
    public var custom: URL
    /// El de NetDeck (~/.config/netdeck/chromaterm.yml).
    public var netdeck: URL
    /// El de serie, el que trae la app (Resaltado/netdeck.yml; nil si no se encuentra).
    public var app: URL?

    public static var defaultCustom: URL { AppPaths.support.appendingPathComponent("resaltado.yml") }
    public static var defaultNetdeck: URL { AppPaths.netdeck.appendingPathComponent("chromaterm.yml") }

    public init(app: URL?, custom: URL = HighlightFiles.defaultCustom, netdeck: URL = HighlightFiles.defaultNetdeck) {
        (self.app, self.custom, self.netdeck) = (app, custom, netdeck)
    }

    /// El archivo de `source`; con «Automático», el personalizado, si no el de NetDeck y si no el de la app.
    /// `exists`: si un archivo está (la demo de Windows guarda el personalizado en memoria).
    public func url(_ source: HighlightSource,
                    exists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }) -> URL? {
        switch source {
        case .custom: custom
        case .netdeck: netdeck
        case .app: app
        case .auto: [custom, netdeck].first(where: exists) ?? app
        }
    }

    /// Si `file` es el de serie (entonces no hay «nuevas de serie» que ofrecer).
    public func isApp(_ file: URL?) -> Bool {
        guard let app, let file else { return false }
        return file.standardizedFileURL == app.standardizedFileURL
    }
}

extension HighlightConfig {
    /// Las reglas encendidas (las apagadas en Ajustes, por su descripción, fuera).
    public func enabledRules(disabled: Set<String>) -> [HighlightRule] {
        rules.filter { !disabled.contains($0.description) }
    }

    /// Los colores con nombre del resaltado («green», «red»…) con el tema `theme`: los del tema (o la paleta del
    /// archivo de reglas, sin «Con los colores del tema») y encima los elegidos a mano para ese tema (`custom`). Sólo
    /// para el texto resaltado: la interfaz no los usa.
    public func palette(for theme: Theme, themeColors: Bool, custom: [String: String]?) -> [String: RGB] {
        let base = themeColors ? theme.highlightPalette : theme.highlightPalette.merging(palette) { $1 }
        let mine = (custom ?? [:]).compactMapValues(RGB.init(hex:))
        return base.merging(mine) { $1 }
    }
}

/// Lo que deja un cambio de las reglas: el texto del archivo personalizado y las listas de Ajustes.
public struct HighlightRuleEdit: Equatable, Sendable {
    public var yaml: String
    public var disabled: Set<String>
    public var dismissed: Set<String>
}

public enum HighlightRuleError: LocalizedError, Equatable {
    /// Hay reglas que no se han podido leer: guardar las borraría.
    case unreadable([String])
    /// No se encuentran las de serie.
    case noBundled

    public var errorDescription: String? {
        switch self {
        case .unreadable(let p):
            L("Hay reglas que no se pueden leer (\(p.joined(separator: " · "))): arréglalas en el editor y pulsa Recargar; así no se pierden")
        case .noBundled: L("No encuentro las reglas de la app")
        }
    }
}

/// Las reglas que se usan, las de serie y lo que guarda Ajustes de ellas: lo que hacen «Guardar», «Añadir las nuevas
/// de serie» y «Restaurar las de serie». No escribe nada: cada app escribe `yaml` (con `SafeFile`) y las listas.
public struct HighlightRuleBook: Sendable {
    /// Las que se usan (el archivo leído).
    public var config: HighlightConfig
    /// Las de serie (nil si no se pueden leer).
    public var bundled: [HighlightRule]?
    /// El archivo que se usa es el de serie.
    public var usingBundled: Bool
    public var disabled: Set<String>
    public var dismissed: Set<String>

    public init(config: HighlightConfig, bundled: [HighlightRule]?, usingBundled: Bool, disabled: Set<String>,
                dismissed: Set<String>) {
        (self.config, self.bundled, self.usingBundled) = (config, bundled, usingBundled)
        (self.disabled, self.dismissed) = (disabled, dismissed)
    }

    /// `rules` en lugar de las de ahora. `renamed`: descripción vieja → nueva (una regla apagada sigue apagada). Las
    /// de serie que se quitan o renombran no se vuelven a ofrecer como «nuevas»; las apagadas que ya no están, fuera.
    public func saving(_ rules: [HighlightRule], renamed: [String: String] = [:]) throws -> HighlightRuleEdit {
        // (las que no se han podido leer no están en `rules`: guardar las borraría; primero, que se arreglen)
        guard config.problems.isEmpty else { throw HighlightRuleError.unreadable(config.problems) }
        var dismissed = dismissed
        if let bundled {
            let kept = Set(rules.map(\.description)), serie = Set(bundled.map(\.description))
            dismissed.formUnion(config.rules.map(\.description).filter { !kept.contains($0) && serie.contains($0) })
        }
        var cfg = config
        cfg.rules = rules
        cfg.problems = []
        var disabled = disabled
        for (old, new) in renamed where disabled.remove(old) != nil { disabled.insert(new) }
        let names = Set(rules.map(\.description))
        return HighlightRuleEdit(yaml: cfg.yaml(), disabled: disabled.filter(names.contains), dismissed: dismissed)
    }

    /// Las de serie que no están en las que se usan (las que ha traído una versión nueva y no llegan a quien tiene las
    /// suyas), sin las quitadas a propósito. Vacío si se usan las de la app.
    public var missingBundled: [HighlightRule] {
        guard !usingBundled, config.problems.isEmpty, let bundled else { return [] }
        return HighlightConfig.missing(from: bundled, in: config.rules).filter { !dismissed.contains($0.description) }
    }

    /// Las de serie que faltan, añadidas cada una en su sitio; las demás no se tocan.
    public func addingMissingBundled() throws -> HighlightRuleEdit {
        guard let bundled else { throw HighlightRuleError.noBundled }
        let offered = bundled.filter { !dismissed.contains($0.description) }
        return try saving(HighlightConfig.addingMissing(from: offered, to: config.rules))
    }

    /// «Restaurar las de serie»: el archivo de la app tal cual y todas las reglas, encendidas.
    public static func restoring(_ bundledText: String) -> HighlightRuleEdit {
        HighlightRuleEdit(yaml: bundledText, disabled: [], dismissed: [])
    }
}

// MARK: - la lista de reglas

extension Array where Element == HighlightRule {
    /// Una copia de la regla `i` justo debajo, con un nombre libre («VLAN 2», «VLAN 3»…); nil si no está.
    public func duplicating(at i: Int) -> (rules: [HighlightRule], copy: HighlightRule)? {
        guard indices.contains(i) else { return nil }
        var list = self, copy = self[i]
        let names = Set(map(\.description))
        var n = 2
        while names.contains("\(copy.description) \(n)") { n += 1 }
        copy.description = "\(copy.description) \(n)"
        list.insert(copy, at: i + 1)
        return (list, copy)
    }

    /// La regla `i` un puesto arriba (-1) o abajo (1); nil si no se puede.
    public func moving(at i: Int, by step: Int) -> [HighlightRule]? {
        let j = i + step
        guard indices.contains(i), indices.contains(j) else { return nil }
        var list = self
        list.swapAt(i, j)
        return list
    }

    /// Sin la regla `i`, sólo si sigue llamándose `name` (si la lista ha cambiado mientras se preguntaba, no se borra
    /// otra); nil si no.
    public func removing(at i: Int, named name: String) -> (rules: [HighlightRule], removed: HighlightRule)? {
        guard indices.contains(i), self[i].description == name else { return nil }
        var list = self
        let gone = list.remove(at: i)
        return (list, gone)
    }

    /// Con `rule` en el puesto `i` (la que se edita) o al final (una nueva; también si `i` ya no está), y el cambio de
    /// nombre para `HighlightRuleBook.saving`.
    public func replacing(at i: Int?, with rule: HighlightRule) -> (rules: [HighlightRule], renamed: [String: String]) {
        var list = self
        guard let i, indices.contains(i) else { return (list + [rule], [:]) }
        let renamed = [list[i].description: rule.description]
        list[i] = rule
        return (list, renamed)
    }

    /// Las descripciones de las demás reglas (no se pueden repetir: el encendido y apagado va por descripción).
    public func takenDescriptions(except rule: HighlightRule?) -> Set<String> {
        Set(map(\.description)).subtracting([rule?.description ?? ""])
    }
}

// MARK: - el editor de una regla

extension HighlightRule {
    /// Los colores de una regla nueva y los de un grupo que se añade.
    public static let newRuleStyle = HighlightStyle(foreground: "cyan", bold: true)
    public static let newGroupStyle = HighlightStyle(foreground: "cyan")

    /// nil si la descripción vale; si no, por qué (vacía o repetida).
    public static func problem(description: String, taken: Set<String>) -> String? {
        let n = description.trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? L("Falta la descripción") : taken.contains(n) ? L("Ya hay otra regla con esa descripción") : nil
    }

    /// Los colores por grupo a partir de las filas del editor (si un grupo se repite, manda la primera).
    public static func styles(_ rows: [(group: Int, style: HighlightStyle)]) -> [Int: HighlightStyle] {
        var out: [Int: HighlightStyle] = [:]
        for r in rows where out[r.group] == nil { out[r.group] = r.style }
        return out
    }

    /// Las filas del editor de esta regla, por grupo.
    public var styleRows: [(group: Int, style: HighlightStyle)] {
        styles.keys.sorted().map { ($0, styles[$0]!) }
    }

    /// El primer grupo sin color (de 0 a `groupCount`); 0 si todos lo tienen.
    public static func nextFreeGroup(used: Set<Int>, groupCount: Int) -> Int {
        (0...Swift.max(0, groupCount)).first { !used.contains($0) } ?? 0
    }

    /// Los grupos que se pueden elegir en una fila (aunque la expresión ya tenga menos, el de la fila sigue): el 0
    /// («todo», el acierto entero) y los de captura.
    public static func groupChoices(groupCount: Int, current: Int) -> [(group: Int, label: String)] {
        Array(Set(0...Swift.max(groupCount, current))).sorted().map { ($0, $0 == 0 ? L("todo") : "\($0)") }
    }
}

extension HighlightStyle {
    /// El color de `value` («cyan» de la paleta o «#rrggbb»).
    public static func color(_ value: String?, palette: [String: RGB]) -> RGB? {
        value.flatMap { palette[$0] ?? RGB(hex: $0) }
    }

    /// Lo que se ve en el selector cerrado: el nombre del color («rosa»), con el hueco si otro da el mismo nombre
    /// («cian f.dim»); «—» sin color.
    public static func shortName(_ value: String?, palette: [String: RGB]) -> String {
        guard let value else { return "—" }
        guard let c = palette[value] else { return value }
        let twice = colorNames.filter { palette[$0]?.nombre == c.nombre }.count > 1
        return twice ? "\(c.nombre) f.\(value)" : c.nombre
    }

    /// Qué reglas usan el color `name`, sin lo que va entre paréntesis ni repetir («Interfaces, Prompt Juniper»):
    /// primero las que colorean todo el acierto; después, las que sólo un trozo (los prompts).
    public static func uses(of name: String, in rules: [HighlightRule]) -> String {
        func has(_ s: HighlightStyle) -> Bool { s.foreground == name || s.background == name }
        let whole = rules.filter { $0.styles[0].map(has) ?? false }
        let part = rules.filter { r in r.styles.contains { $0.key != 0 && has($0.value) } }
        var seen = Set<String>()
        return (whole + part).map { $0.description.components(separatedBy: " (")[0] }.filter { seen.insert($0).inserted }.joined(separator: ", ")
    }

    /// «rosa, f.cyan» o «#ff0000» (para la ayuda y el lector de pantalla).
    public static func fullName(_ value: String, palette: [String: RGB]) -> String {
        palette[value].map { "\($0.nombre), f.\(value)" } ?? value
    }
}

// MARK: - la muestra de las vistas previas

/// El texto de muestra de las vistas previas del resaltado (Ajustes, asistente, temas y editor de reglas) y cómo queda
/// coloreado, en trozos que cada app pinta a su manera.
public enum HighlightSample {
    public static let text = """
        admin@core-01> show interfaces terse | match "xe-|ae"
        xe-0/0/0   up   up     inet 192.0.2.1/30
        xe-0/0/1   up   down
        ae0        up   up     inet 192.0.2.5/30   2001:db8::1/64
        core-01#show ip bgp summary
        192.0.2.2   4  65001   1234   1200   Established
        Rx power: -27.80 dBm   Tx power: -2.10 dBm
        CRC errors 15, input errors 3, 0 drops
        2026-10-13 14:51:02 %LINK-3-UPDOWN: Interface GigabitEthernet0/1, changed state to down
        tu.usuario@bastion:~$ ping -c1 192.0.2.1
        64 bytes from 192.0.2.1: icmp_seq=1 ttl=64 time=1.23 ms --- 0% packet loss
        A:admin@PE-MAD-01# show port 1/1/c1/1
        Admin State       : Up                Oper State        : Down
        12 2026/10/17 10:12:01 CEST MAJOR: PORT #2004 Base Port 1/1/c1/1 lag-10 · CLEARED
        """

    /// La muestra con primero las líneas que colorea `rule` (para verla al momento en el editor).
    public static func ordered(for rule: HighlightRule) -> String {
        let h = Highlighter(rules: [rule], palette: [:])
        let lines = text.components(separatedBy: "\n")
        let hit = lines.filter { !h.styledRuns($0).isEmpty }
        return (hit + lines.filter { !hit.contains($0) }).joined(separator: "\n")
    }

    /// Cuántas líneas de `sample` colorea `h` («Colorea N líneas de la muestra»).
    public static func coloredLines(_ sample: String, with h: Highlighter) -> Int {
        sample.components(separatedBy: "\n").filter { !h.styledRuns($0).isEmpty }.count
    }

    /// Un trozo con un solo estilo, con los colores ya resueltos (nil = los del terminal).
    public struct Span: Equatable, Sendable {
        public var text: String
        public var foreground: RGB?
        public var background: RGB?
        public var bold = false
        public var italic = false
        public var underline = false
    }

    /// `sample` (varias líneas) en trozos coloreados con `h` (nil = sin resaltar), con «\n» entre las líneas.
    public static func spans(_ sample: String, with h: Highlighter?, palette: [String: RGB]) -> [Span] {
        var out: [Span] = []
        let lines = sample.components(separatedBy: "\n")
        for (n, line) in lines.enumerated() {
            var cursor = line.startIndex
            func plain(_ upTo: String.Index) {
                if cursor < upTo { out.append(Span(text: String(line[cursor..<upTo]))) }
            }
            for (r, st) in h?.styledRuns(line) ?? [] {
                plain(r.lowerBound)
                out.append(Span(text: String(line[r]), foreground: HighlightStyle.color(st.foreground, palette: palette),
                                background: HighlightStyle.color(st.background, palette: palette),
                                bold: st.bold, italic: st.italic, underline: st.underline))
                cursor = r.upperBound
            }
            plain(line.endIndex)
            if n < lines.count - 1 { out.append(Span(text: "\n")) }
        }
        return out
    }

    /// Un fondo de la muestra: desde `start`, `length` unidades UTF-16 del texto mostrado.
    public struct Background: Equatable, Sendable {
        public let start: Int
        public let length: Int
        public let color: RGB
        /// La letra del trozo (nil: la del control). El `TextHighlighter` la pinta en negro si no se le dice.
        public let foreground: RGB?
    }

    /// Los fondos de `spans` dentro de `shown`, el texto que arma el control con esos trozos (Windows: un `Run` no
    /// tiene fondo y se pinta con `TextHighlighter`, que cuenta en UTF-16). Cada trozo se busca a partir del anterior,
    /// así que da igual cómo cuente el control los saltos de línea («\n» o «\r\n»).
    public static func backgrounds(_ spans: [Span], in shown: String) -> [Background] {
        let todo = Array(shown.utf16)
        var out: [Background] = [], cursor = 0
        for span in spans where !span.text.allSatisfy(\.isNewline) {
            let trozo = Array(span.text.utf16)
            guard cursor + trozo.count <= todo.count,
                  let i = (cursor...(todo.count - trozo.count)).first(where: { todo[$0..<$0 + trozo.count].elementsEqual(trozo) })
            else { continue }
            cursor = i + trozo.count
            if let c = span.background {
                out.append(Background(start: i, length: trozo.count, color: c, foreground: span.foreground))
            }
        }
        return out
    }
}
