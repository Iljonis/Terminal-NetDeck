#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// abiertas.json: las pestañas de cada ventana al salir (o al actualizar), para volver a abrirlas cada una en su ventana
/// y en su sitio. Lee también el formato de antes (una lista de pestañas: una sola ventana).
public struct OpenWindows: Codable, Hashable, Sendable {
    public struct Window: Codable, Hashable, Sendable {
        public var tabs: [ConnectionRoute]
        /// Dónde estaba, en las coordenadas de pantalla de cada sistema; nil = donde toque.
        public var frame: CGRect?
        /// Sólo en Windows, donde cada ventana es un proceso (en el Mac no se guardan): qué copia de la app la tiene,
        /// si es una pestaña suelta y si estaba maximizada.
        public var owner: String?
        public var detached: Bool?
        public var maximized: Bool?

        public init(tabs: [ConnectionRoute], frame: CGRect? = nil, owner: String? = nil,
                    detached: Bool? = nil, maximized: Bool? = nil) {
            self.tabs = tabs
            self.frame = frame
            self.owner = owner
            self.detached = detached
            self.maximized = maximized
        }

        enum CodingKeys: String, CodingKey {
            case tabs = "pestañas"
            case frame = "marco"
            case owner = "dueño"
            case detached = "suelta"
            case maximized = "maximizada"
        }
    }

    public var windows: [Window]

    public init(windows: [Window] = []) { self.windows = windows }

    enum CodingKeys: String, CodingKey {
        case windows = "ventanas"
    }

    /// Todas las pestañas, ventana a ventana.
    public var tabs: [ConnectionRoute] { windows.flatMap(\.tabs) }
    public var isEmpty: Bool { tabs.isEmpty }

    /// Sin las pestañas a este mismo Mac (127.x/localhost) y sin ventanas que se queden vacías.
    public func withoutLoopback() -> OpenWindows {
        OpenWindows(windows: windows.compactMap { w in
            var kept = w
            kept.tabs = w.tabs.filter { !$0.isLoopback }
            return kept.tabs.isEmpty ? nil : kept
        })
    }

    /// Las ventanas que no son de ninguna copia abierta de la app: las de la última vez.
    public func closed(isAlive: (String) -> Bool) -> OpenWindows {
        OpenWindows(windows: windows.filter { $0.owner.map(isAlive) != true })
    }

    /// Lo que queda al guardar la copia `owner` sus ventanas: las de las otras copias abiertas se respetan. Las de las
    /// cerradas se sustituyen por las propias; sin nada propio y con `keepingClosed` (aún sin reabrir), se quedan.
    public func replacing(owner: String, with mine: [Window], keepingClosed: Bool,
                          isAlive: (String) -> Bool) -> OpenWindows {
        let others = windows.filter { $0.owner != owner && $0.owner.map(isAlive) == true }
        let old = mine.isEmpty && keepingClosed ? closed(isAlive: isAlive).windows.filter { $0.owner != owner } : []
        return OpenWindows(windows: others + old + mine)
    }

    /// El formato de ahora o el de antes; nil si no es ninguno de los dos.
    public static func decode(_ data: Data) -> OpenWindows? {
        let d = JSONDecoder()
        if let now = try? d.decode(OpenWindows.self, from: data) { return now }
        if let old = try? d.decode([ConnectionRoute].self, from: data) { return OpenWindows(windows: [Window(tabs: old)]) }
        return nil
    }

    public func encoded() throws -> Data { try JSONEncoder().encode(self) }
}

/// Dónde abrir una ventana: entera dentro de una pantalla (la que toca), sin taparse con la barra de menús ni el Dock.
/// Coordenadas de pantalla de macOS (origen abajo a la izquierda); `screens`, los `visibleFrame` de cada pantalla.
public enum WindowPlacement {
    /// Una ventana nueva con la pestaña soltada en `point`: queda con su barra de pestañas bajo el puntero (`grab`: dónde
    /// cae el puntero, medido desde arriba a la izquierda de la ventana), en la pantalla en la que se ha soltado.
    public static func frame(droppingAt point: CGPoint, size: CGSize, grab: CGPoint, screens: [CGRect]) -> CGRect {
        let wanted = CGRect(x: point.x - grab.x, y: point.y + grab.y - size.height, width: size.width, height: size.height)
        guard let screen = screens.first(where: { $0.contains(point) }) ?? nearest(to: point, in: screens) else { return wanted }
        return fit(wanted, in: screen)
    }

    /// Un marco guardado, si la pantalla en la que estaba sigue ahí (al menos su centro); si no, nil: que la ventana salga
    /// donde macOS la ponga.
    public static func restored(_ frame: CGRect, screens: [CGRect]) -> CGRect? {
        guard frame.width >= 1, frame.height >= 1,
              let screen = screens.first(where: { $0.contains(CGPoint(x: frame.midX, y: frame.midY)) }) else { return nil }
        return fit(frame, in: screen)
    }

    /// Un marco guardado con el tamaño mínimo de la ventana (`minimum`, el marco entero, con la barra de título) ya
    /// aplicado: crece hacia abajo desde el borde de arriba y después se encaja en su pantalla. Si se encajase antes,
    /// la ventana crecería después hasta su mínimo y podría quedar bajo el Dock.
    public static func restored(_ frame: CGRect, minimum: CGSize, screens: [CGRect]) -> CGRect? {
        let size = CGSize(width: max(frame.width, minimum.width), height: max(frame.height, minimum.height))
        return restored(CGRect(x: frame.minX, y: frame.maxY - size.height, width: size.width, height: size.height),
                        screens: screens)
    }

    /// Dentro de `screen`: si es más grande, se encoge; si se sale, se mete.
    public static func fit(_ r: CGRect, in screen: CGRect) -> CGRect {
        let w = min(r.width, screen.width), h = min(r.height, screen.height)
        let x = min(max(r.minX, screen.minX), screen.maxX - w)
        let y = min(max(r.minY, screen.minY), screen.maxY - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private static func nearest(to p: CGPoint, in screens: [CGRect]) -> CGRect? {
        func distance(_ r: CGRect) -> CGFloat {
            let dx = max(r.minX - p.x, 0, p.x - r.maxX), dy = max(r.minY - p.y, 0, p.y - r.maxY)
            return dx * dx + dy * dy
        }
        return screens.min { distance($0) < distance($1) }
    }
}
