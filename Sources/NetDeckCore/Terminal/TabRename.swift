import Foundation

/// El nombre que le pones a una pestaña («Renombrar la pestaña…»): se queda mientras sigas en el mismo equipo (también
/// al reconectar o en el modo configuración) y se quita solo cuando sale el prompt de otro equipo.
public struct TabRename: Hashable, Sendable {
    public private(set) var name: String?
    /// El equipo en el que se puso (nil: aún no había prompt; entonces es el primero que salga).
    public private(set) var device: String?

    public init() {}

    /// Ponerlo (vacío o nil: quitarlo) estando en `device`.
    public mutating func set(_ name: String?, on device: String?) {
        let n = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.name = n.isEmpty ? nil : n
        self.device = self.name == nil ? nil : device
    }

    /// Ha salido el prompt de `d`. true si el nombre se ha quitado (es otro equipo).
    @discardableResult
    public mutating func deviceChanged(to d: String) -> Bool {
        guard name != nil else { return false }
        guard let mine = device else { device = d; return false }
        guard mine != d else { return false }
        name = nil
        device = nil
        return true
    }
}

/// En qué equipo está la pestaña (lo dice su prompt) y cómo se llama: el nombre que le has puesto o, si no, sólo el
/// equipo de destino (o en el que se está ahora, si se ha saltado a otro).
public struct TabPlace: Hashable, Sendable {
    /// Equipo en el que estás de verdad: «core-01».
    public private(set) var device: String?
    /// El hostname del propio destino: el primer prompt en él (con salto a mano, el primero tras escribir el ssh).
    private var home: String?
    private var renamed = TabRename()

    /// El nombre puesto a mano: se queda mientras sigas en el mismo equipo.
    public var customTitle: String? { renamed.name }

    public init() {}

    public mutating func rename(_ name: String?) { renamed.set(name, on: device) }

    /// Otra conexión en la misma pestaña.
    public mutating func reconnected() { home = nil }

    /// La línea del cursor: true si es el prompt de otro equipo. `arrived`: ya se ha llegado al destino.
    public mutating func follow(_ line: String, arrived: Bool) -> Bool {
        guard let d = PromptDevice.name(line, previous: device), d != device else { return false }
        if home == nil, arrived { home = d }
        device = d
        renamed.deviceChanged(to: d)
        return true
    }

    public func title(_ route: ConnectionRoute) -> String { customTitle ?? route.tabTitle(device: device, home: home) }

    /// El camino entero, para la ayuda de la pestaña: «core-01 ⟵ bastion · en el salto: ssh … · ahora en pe-mad-02».
    public func path(_ route: ConnectionRoute) -> String {
        var out = route.title
        if let cmd = route.thenCommand { out += L(" · en el salto: \(cmd)") }
        let now = route.tabTitle(device: device, home: home)
        if now != route.tabTitle(device: nil) { out += L(" · ahora en \(now)") }
        return out
    }
}
