import Foundation
import Observation

/// Lo que se escribe en el editor de una regla de resaltado, igual en las dos apps: qué falta, si vale y la regla que sale.
public struct HighlightRuleDraft {
    /// El color de un grupo.
    public struct Row: Identifiable, Equatable, Sendable {
        public let id = UUID()
        public var group: Int
        public var style: HighlightStyle
    }

    public var name: String
    public var regex: String
    public var exclusive: Bool
    public var rows: [Row]
    /// El texto de la vista previa, que se puede cambiar.
    public var sample: String
    /// Las descripciones de las otras reglas: no se pueden repetir (el encendido/apagado va por descripción).
    private let taken: Set<String>

    /// `rule` nil: una nueva. La muestra empieza por las líneas que ya colorea, para verla al momento.
    public init(_ rule: HighlightRule?, taken: Set<String>) {
        self.taken = taken
        name = rule?.description ?? ""
        regex = rule?.source ?? ""
        exclusive = rule?.exclusive ?? false
        rows = (rule?.styleRows ?? [(0, HighlightRule.newRuleStyle)]).map { Row(group: $0.group, style: $0.style) }
        sample = rule.map(HighlightSample.ordered(for:)) ?? HighlightSample.text
    }

    public var nameProblem: String? { HighlightRule.problem(description: name, taken: taken) }
    public var regexProblem: String? { HighlightRule.problem(regex: regex) }

    /// La regla tal como está escrita; nil si la expresión no vale.
    public var rule: HighlightRule? {
        guard regexProblem == nil else { return nil }
        return try? HighlightRule(description: name.trimmingCharacters(in: .whitespaces), regex: regex,
                                  styles: HighlightRule.styles(rows.map { ($0.group, $0.style) }), exclusive: exclusive)
    }

    /// La que se puede guardar: con descripción propia y algún color.
    public var saveable: HighlightRule? { nameProblem == nil && !rows.isEmpty ? rule : nil }

    /// «Añadir color para un grupo»: el primero que no lo tenga.
    public mutating func addRow() {
        rows.append(Row(group: HighlightRule.nextFreeGroup(used: Set(rows.map(\.group)), groupCount: rule?.groupCount ?? 0),
                        style: HighlightRule.newGroupStyle))
    }
}

/// Lo que se hace con las reglas en Ajustes → Resaltado y lo que se dice después, igual en las dos apps. Cada una dice en
/// `Host` de dónde salen y cómo se guardan (nil = bien; si no, el error).
@MainActor @Observable
public final class HighlightRuleActions {
    @MainActor
    public struct Host {
        var rules: () -> [HighlightRule]
        /// Las de serie que faltan en las tuyas.
        var missing: () -> [HighlightRule]
        /// Las reglas y, de las que cambian de descripción, la vieja → la nueva.
        var save: ([HighlightRule], [String: String]) -> String?
        var addMissing: () -> String?
        var restore: () -> String?
        var ask: EditorAsk

        public init(rules: @escaping () -> [HighlightRule], missing: @escaping () -> [HighlightRule],
                    save: @escaping ([HighlightRule], [String: String]) -> String?, addMissing: @escaping () -> String?,
                    restore: @escaping () -> String?, ask: EditorAsk) {
            (self.rules, self.missing, self.save) = (rules, missing, save)
            (self.addMissing, self.restore, self.ask) = (addMissing, restore, ask)
        }
    }

    public private(set) var message = ""
    public var failed: Bool { message.hasPrefix("✗") }
    @ObservationIgnored private let once = OneAtATime()

    public init() {}

    private func say(_ error: String?, ok: String) { message = error.map { "✗ \($0)" } ?? ok }

    /// Lo que sale del editor: en el sitio de la que se editaba o, sin `index`, una nueva.
    public func store(_ rule: HighlightRule, at index: Int?, _ host: Host) {
        let (list, renamed) = host.rules().replacing(at: index, with: rule)
        say(host.save(list, renamed), ok: L("✓ Regla «\(rule.description)» guardada"))
    }

    public func duplicate(_ i: Int, _ host: Host) {
        guard let (list, copy) = host.rules().duplicating(at: i) else { return }
        say(host.save(list, [:]), ok: L("✓ Duplicada: «\(copy.description)»"))
    }

    public func move(_ i: Int, by step: Int, _ host: Host) {
        guard let list = host.rules().moving(at: i, by: step) else { return }
        say(host.save(list, [:]), ok: "")
    }

    public func addMissing(_ host: Host) {
        let missing = host.missing()
        say(host.addMissing(), ok: L("✓ Añadidas: \(missing.map(\.description).joined(separator: " · "))"))
    }

    public func delete(_ i: Int, _ host: Host) {
        let list = host.rules()
        guard list.indices.contains(i) else { return }
        let name = list[i].description
        once { [self] in
            guard await host.ask.confirm(L("¿Borrar la regla «\(name)»?"),
                                         L("Queda una copia del archivo anterior (resaltado.yml.anterior)."),
                                         ok: L("Borrar"), destructive: true) else { return }
            // (con lo que haya ahora: si mientras se preguntaba cambió la lista, no se borra otra)
            guard let (rest, gone) = host.rules().removing(at: i, named: name) else { return }
            say(host.save(rest, [:]), ok: L("✓ Borrada «\(gone.description)»"))
        }
    }

    public func restore(_ host: Host) {
        once { [self] in
            guard await host.ask.confirm(L("¿Volver a las reglas de serie?"),
                                         L("Tus reglas personalizadas se sustituyen (queda copia en resaltado.yml.anterior) y se encienden todas."),
                                         ok: L("Restaurar"), destructive: true) else { return }
            say(host.restore(), ok: L("✓ Reglas de serie restauradas"))
        }
    }
}

/// Un color con nombre del resaltado en Ajustes: el que lleva con el tema, si se lee sobre su fondo y qué reglas lo usan.
public struct HighlightSwatch: Equatable, Identifiable, Sendable {
    public let name: String
    public let color: RGB
    /// Si no, va con la letra del tema y un borde en la muestra (como «dark»).
    public let readable: Bool
    public let uses: String
    /// Elegido a mano para este tema.
    public let custom: Bool
    public var id: String { name }

    public static func all(_ palette: [String: RGB], on theme: Theme, custom: [String: String]?, rules: [HighlightRule]) -> [Self] {
        HighlightStyle.colorNames.map { name in
            let color = palette[name] ?? theme.text
            return Self(name: name, color: color, readable: color.contraste(theme.background) >= 3,
                        uses: HighlightStyle.uses(of: name, in: rules), custom: custom?[name] != nil)
        }
    }
}
