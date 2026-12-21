/// Para quién es la rueda cuando la aplicación no ha pedido el ratón, como en el Mac (SwiftTerm lo hace allí solo):
/// en el búfer alterno (vim, less, man) son flechas; fuera de él, el historial.
public enum WheelRoute: Equatable, Sendable {
    case scrollback, arrows, none

    public static func resolve(shift: Bool, alternateBuffer: Bool, alternateScroll: Bool) -> WheelRoute {
        guard alternateBuffer else { return .scrollback }
        return !shift && alternateScroll ? .arrows : .none
    }

    /// Las flechas de `lines` líneas, en el modo de cursor que haya pedido la aplicación.
    public static func keys(up: Bool, applicationCursor: Bool, lines: Int) -> String {
        String(repeating: "\u{1b}" + (applicationCursor ? "O" : "[") + (up ? "A" : "B"), count: max(0, lines))
    }
}
