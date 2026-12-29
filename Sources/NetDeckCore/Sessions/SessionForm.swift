import Foundation

// Las opciones de los desplegables y los avisos del formulario de una sesión (`SessionDraft`), iguales en las dos apps.

public typealias FormOptions<Value> = [(value: Value, label: String)]

extension EditableSession {
    /// Lo que se dice bajo el nombre: el problema o el alias con el que la conoce ssh.
    public var nameNote: (text: String, isProblem: Bool)? {
        if name.trimmed.isEmpty { return (L("El nombre es obligatorio"), true) }
        // (un alias escrito a mano en el archivo)
        if !Self.isValidName(name) { return (L("«\(name)»: el alias para ssh no puede llevar espacios ni * ? !"), true) }
        return label.isEmpty ? nil : (L("Alias para ssh y saltos: «\(name)»"), false)
    }

    /// Con algo ya puesto en «Más opciones», se enseñan siempre.
    public var hasAdvanced: Bool { !extra.isEmpty || !terminal.isEmpty }

    /// «Opciones de SSH» y «Notas»: una por línea, sin las vacías.
    public var extraText: String {
        get { extra.joined(separator: "\n") }
        set { extra = Self.lines(newValue) }
    }
    public var notesText: String {
        get { notes.joined(separator: "\n") }
        set { notes = Self.lines(newValue) }
    }

    private static func lines(_ text: String) -> [String] {
        text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

/// Con qué contraseña entra una sesión: los dos desplegables, la que se usará de verdad (en el orden en que se prueban) y
/// la que se cambia con «Cambiar contraseña…».
public struct SessionPassword {
    public let own: FormOptions<String>
    public let group: FormOptions<String>
    public let inUse: String
    /// La asignada no está en el Llavero.
    public let missing: Bool
    /// nil: no hay ninguna (no se crea una de usuario@equipo: para eso está «Nueva…»).
    public let assigned: CredentialRef?
}

extension SessionDraft {
    /// «¿Hay que pasar por otro equipo?»: directo, el salto escrito a mano en el archivo si lo hay, o una de las demás.
    public func jumps(of s: EditableSession) -> FormOptions<String> {
        let others = file.sessions.filter { $0.name != s.name }
        return [("", L("No, voy directo"))]
            + (s.jump.isEmpty || others.contains { $0.name == s.jump } ? [] : [(s.jump, s.jump)])
            + others.map { ($0.name, $0.displayName) }
    }

    /// `known`: las del Llavero.
    public func password(of s: EditableSession, known: [CredentialRef], byDefault: DefaultCredential?) -> SessionPassword {
        let user = s.user.isEmpty ? AppPaths.userName : s.user, host = s.host.isEmpty ? s.name : s.host
        let hasDevice = known.contains(.device(user, host))
        let names = Self.namedAccounts(known)
        let ofGroup = file.groupCredentials[s.group] ?? ""
        func missing(_ name: String) -> FormOptions<String> {
            name.isEmpty || names.contains(name) ? [] : [(name, L("\(name) (no está en el Llavero)"))]
        }
        let automatic = !ofGroup.isEmpty ? L("La del grupo: \(ofGroup)")
            : hasDevice ? L("La propia de este equipo")
            : byDefault.flatMap { $0.user == user ? L("La predeterminada: \($0.name)") : nil } ?? L("La escribo yo")
        var own: FormOptions<String> = [("", automatic)]
        if s.credential == "-" || (!ofGroup.isEmpty && hasDevice) {
            own.append(("-", hasDevice ? L("La propia de este equipo") : L("Ninguna del grupo")))
        }
        own += (s.credential == "-" ? [] : missing(s.credential)) + names.map { ($0, "🔑 \($0)") }

        let named = file.namedCredential(of: s)
        let ref: CredentialRef = named.map { .named($0.name) } ?? .device(user, host)
        return SessionPassword(
            own: own, group: [("", L("(ninguna)"))] + missing(ofGroup) + names.map { ($0, "🔑 \($0)") },
            inUse: named.map { $0.fromGroup ? L("Usa: 🔑 \($0.name) (la del grupo)") : L("Usa: 🔑 \($0.name)") }
                ?? (hasDevice ? L("Usa: la de \(user)@\(host)") : L("Usa: ninguna (a mano)")),
            missing: named != nil && !known.contains(ref), assigned: named != nil || hasDevice ? ref : nil)
    }

    /// Lo que se avisa antes de cambiar la de la sesión elegida, si también es la de otras: las del borrador y las de un
    /// ssh_config ajeno, que están en `sessions` y no en el archivo de la app.
    public func sharing(_ ref: CredentialRef, in sessions: SessionManager) -> String? {
        let mine = Set(saved.sessions.map(\.name))
        let all = SessionManager(profiles: SSHConfigParser().parse(file.render()) + sessions.profiles.filter { !mine.contains($0.name) })
        guard let p = session.flatMap({ all.profile(named: $0.name) }) else { return nil }
        let others = all.others(using: ref, than: p.stage)
        return others.isEmpty ? nil : SharedPassword(ref: ref, others: others).warning
    }

    /// Las que se pueden elegir por su nombre («-» es «la propia de este equipo»).
    public static func namedAccounts(_ known: [CredentialRef]) -> [String] {
        known.filter { $0.service == .named && $0.account != "-" }.map(\.account)
    }
}

/// Perfil de la pestaña: cada campo, de serie, «Heredar» lo de Ajustes (y sigue sus cambios).
extension TerminalProfile {
    /// Lo que pone ahora Ajustes en lo que se hereda.
    public struct Inherited {
        let theme, font: String
        let size, lineSpacing: Double
        let scrollback: Int

        /// `size`: el heredado, con el tema de la sesión si tiene uno (el mismo cálculo que la pestaña).
        public init(theme: String, font: String, size: Double, lineSpacing: Double, scrollback: Int) {
            (self.theme, self.font, self.size, self.lineSpacing, self.scrollback) = (theme, font, size, lineSpacing, scrollback)
        }
    }

    private static func inherit(_ value: String) -> String { L("Heredar (\(value))") }

    public func themeOptions(_ i: Inherited, all: [Theme]) -> FormOptions<String> {
        [("", Self.inherit(i.theme))]
            + (theme.isEmpty || all.contains { $0.id == theme } ? [] : [(theme, L("\(theme) (no está)"))])
            + all.map { ($0.id, $0.name) }
    }

    public func fontOptions(_ i: Inherited, installed: [String]) -> FormOptions<String> {
        [("", Self.inherit(i.font))]
            + (fontFamily.isEmpty || installed.contains(fontFamily) ? [] : [(fontFamily, L("\(fontFamily) (no instalada)"))])
            + installed.map { ($0, $0) }
    }

    public func sizeOptions(_ i: Inherited) -> FormOptions<Double> {
        [(0, Self.inherit(L("\(Int(i.size)) pt")))]
            + stride(from: TerminalFont.sizes.lowerBound, through: TerminalFont.sizes.upperBound, by: 1).map { ($0, L("\(Int($0)) pt")) }
    }

    public func spacingOptions(_ i: Inherited) -> FormOptions<Double> {
        let steps = [0.9, 1.0, 1.05, 1.1, 1.15, 1.2, 1.25, 1.3, 1.4, 1.5]
        func text(_ x: Double) -> String { String(format: "%.2f", locale: .current, x) }
        return [(0, Self.inherit(text(i.lineSpacing)))]
            + (steps + (lineSpacing == 0 || steps.contains(lineSpacing) ? [] : [lineSpacing])).map { ($0, text($0)) }
    }

    /// Las líneas guardadas en el desplegable; 0: heredar.
    public var savedLines: Int {
        get { scrollback ?? 0 }
        set { scrollback = newValue == 0 ? nil : newValue }
    }

    public func scrollbackOptions(_ i: Inherited) -> FormOptions<Int> {
        let lines = TerminalHistory.options + (scrollback.map { TerminalHistory.options.contains($0) ? [] : [$0] } ?? [])
        return [(0, Self.inherit(TerminalHistory.label(i.scrollback)))] + lines.map { ($0, TerminalHistory.label($0)) }
    }

    public static var metaOptions: FormOptions<Bool?> {
        [(nil, inherit(L("escribe «@», «#», «|»…"))), (false, L("Escribe «@», «#», «|»… (teclado español)")),
         (true, L("Como Meta (Esc + tecla: emacs, readline)"))]
    }

    public static var backspaceOptions: FormOptions<Bool?> {
        [(nil, inherit("DEL")), (false, L("Envía DEL (^?)")), (true, L("Envía ^H (equipos antiguos, consolas)"))]
    }
}
