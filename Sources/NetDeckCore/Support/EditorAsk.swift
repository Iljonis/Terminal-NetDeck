/// Cómo pregunta un editor común a las dos apps: cada una lo enseña con su aviso (`ThemedAlert` en el Mac, `Pregunta` en
/// Windows) y devuelve el botón pulsado y lo escrito en el campo.
@MainActor
public struct EditorAsk {
    public struct Question: Sendable {
        public let title, message: String
        public let buttons: [String]
        public let destructive: Int?
        /// Lo que trae escrito el campo, si lo lleva.
        public let field: String?
    }

    let run: @MainActor (Question) async -> (button: Int, text: String)

    public init(_ run: @escaping @MainActor (Question) async -> (button: Int, text: String)) { self.run = run }

    func callAsFunction(_ title: String, _ message: String = "", buttons: [String], destructive: Int? = nil) async -> Int {
        await run(Question(title: title, message: message, buttons: buttons, destructive: destructive, field: nil)).button
    }

    func confirm(_ title: String, _ message: String, ok: String, destructive: Bool = false) async -> Bool {
        await self(title, message, buttons: [ok, L("Cancelar")], destructive: destructive ? 0 : nil) == 0
    }

    /// Con cambios sin guardar: guardar, descartar o quedarse (`false`, también si no se han podido guardar).
    func leave(_ title: String, save: () -> Bool) async -> Bool {
        switch await self(title, buttons: [L("Guardar"), L("Descartar"), L("Cancelar")]) {
        case 0: return save()
        case 1: return true
        default: return false
        }
    }

    /// Un nombre, sin los espacios de los lados; nil si se cancela o se deja vacío.
    func name(_ title: String, value: String = "") async -> String? {
        let r = await run(Question(title: title, message: "", buttons: [L("Aceptar"), L("Cancelar")], destructive: nil, field: value))
        return r.button == 0 && !r.text.trimmed.isEmpty ? r.text.trimmed : nil
    }
}

/// Una acción a la vez (un aviso abierto, un guardado…): los clics seguidos no la repiten.
@MainActor
final class OneAtATime {
    private var busy = false

    func callAsFunction(_ action: @escaping @MainActor () async -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            await action()
            busy = false
        }
    }
}
