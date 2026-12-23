/// Cuándo se avisa antes de cortar conexiones y qué se pregunta: la misma regla en las dos apps, que sólo pintan el
/// aviso. nil: no hay nada que cortar y se cierra sin preguntar.
public enum CloseGuard {
    public struct Question: Equatable, Sendable {
        public let title: String
        public let message: String
        public let confirm: String
    }

    /// Cerrar una ventana (el botón de cerrar). `live`, sus pestañas que siguen en marcha; `isLast`, que con ella se sale
    /// de la app.
    public static func closingWindow(live: Int, isLast: Bool) -> Question? {
        guard live > 0 else { return nil }
        return Question(
            title: isLast ? L("¿Cerrar la ventana y salir de Terminal NetDeck?") : L("¿Cerrar esta ventana y sus \(live) pestañas?"),
            message: isLast ? L("Se cortan sus \(live) conexiones; al volver a abrir la app podrás reabrir sus pestañas.")
                            : L("Se cortan sus conexiones; las de las otras ventanas siguen abiertas."),
            confirm: L("Cerrar la ventana"))
    }

    /// Salir de la app. `connections`, las conexiones a equipos abiertas en todas las ventanas
    /// (`ConnectionRoute.asksBeforeQuit`).
    public static func quitting(connections: Int) -> Question? {
        guard connections > 0 else { return nil }
        return Question(
            title: L("¿Salir de Terminal NetDeck?"),
            message: connections == 1 ? L("Se corta la conexión abierta; al volver a abrir la app podrás reabrir las pestañas.")
                                      : L("Se cortan las \(connections) conexiones abiertas; al volver a abrir la app podrás reabrir las pestañas."),
            confirm: L("Salir"))
    }
}
