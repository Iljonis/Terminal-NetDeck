import Foundation

/// El halo de neón del Mac (`.shadow(color:radius:)` de SwiftUI, sin desplazamiento) para quien no tiene sombras de
/// color (Windows sin Composition): cómo cae la luz fuera de una forma, de un punto o de una línea fina. En qué temas
/// brilla lo dice `Theme.glows`. La sombra de radio r se toma como un desenfoque gaussiano de sigma r (en las formas)
/// que se apaga a 3r; las líneas finas, con su propia curva (ver `extent`).
public enum NeonGlow {
    /// Un aro del halo: de `inner` a `inner + width` px fuera del borde, con esa fracción del color.
    public struct Ring: Equatable, Sendable {
        public let inner: Double
        public let width: Double
        public let alpha: Double
    }

    /// Una parada de degradado: `offset` de 0 a 1 y la fracción del color.
    public struct Stop: Equatable, Sendable {
        public let offset: Double
        public let alpha: Double
    }

    /// Hasta dónde llega el halo fuera del borde (0: sin halo).
    /// (09-12, el autor: en Windows el brillo se veía más flojo que en el Mac. La sombra de Core Animation de radio r
    /// tiene σ ≈ r, no r/2 como se suponía: con r/2 el halo de las formas salía la mitad de ancho y más apagado. Ahora
    /// σ = r y llega hasta 3σ; las líneas finas siguen con su curva, que con σ = r quedarían más tenues, no más.)
    public static func extent(_ radius: Double) -> Double { max(0, 3 * radius) }

    /// Hasta dónde llega el halo de una línea fina (`lineStops`).
    public static func lineExtent(_ radius: Double) -> Double { max(0, 2 * radius) }

    /// Luz a `distance` px fuera del borde de una forma rellena (la mitad en el borde): 1 − Φ(d/σ) con σ = r, con la
    /// aproximación logística de la normal (sólo `exp`, igual en macOS y en Windows).
    public static func edge(_ distance: Double, radius: Double) -> Double {
        guard radius > 0 else { return 0 }
        return 1 / (1 + exp(1.702 * distance / radius))
    }

    /// Luz a `distance` px del centro de una línea de `width` px: la gaussiana, con el pico que da una línea tan fina.
    public static func line(_ distance: Double, radius: Double, width: Double = 1) -> Double {
        guard radius > 0 else { return 0 }
        let sigma = radius / 2
        return min(1, width / (sigma * (2 * Double.pi).squareRoot())) * exp(-distance * distance / (2 * sigma * sigma))
    }

    /// Los aros que imitan la sombra de una forma, para pintarlos **unos encima de otros**: todos nacen en el borde y
    /// cada uno llega `step` px más lejos que el anterior; juntos dan en cada píxel la luz de la sombra. (20-12: eran 6
    /// aros de 4 px puestos uno a continuación de otro y en Windows se veían como un marco escalonado; pegados, además,
    /// dejan costuras en las curvas y con la pantalla al 125 o 150 %.)
    public static func rings(radius: Double, opacity: Double, step: Double = 1) -> [Ring] {
        let total = extent(radius)
        guard step > 0, total >= 1, opacity > 0 else { return [] }
        let count = Int((total / step).rounded(.up))
        let width = total / Double(count)
        var aros: [Ring] = []
        var fuera = 0.0                                         // (la luz que ya ponen los aros que llegan más lejos)
        for paso in (0..<count).reversed() {
            let luz = min(1, opacity * edge((Double(paso) + 0.5) * width, radius: radius))
            aros.append(Ring(inner: 0, width: Double(paso + 1) * width, alpha: 1 - (1 - luz) / (1 - fuera)))
            fuera = luz
        }
        return aros.reversed()
    }

    /// Degradado radial del halo de un punto de `diameter` px, en un círculo de `diameter + 2·extent` (el centro del
    /// degradado es el del punto; el último paso, transparente).
    public static func dotStops(diameter: Double, radius: Double, opacity: Double, steps: Int = 4) -> [Stop] {
        let total = extent(radius)
        guard total > 0, opacity > 0, diameter > 0, steps > 0 else { return [] }
        let outer = diameter / 2 + total
        return [Stop(offset: 0, alpha: opacity)] + (0...steps).map { k in
            let d = total * Double(k) / Double(steps)
            return Stop(offset: (diameter / 2 + d) / outer, alpha: k == steps ? 0 : opacity * edge(d, radius: radius))
        }
    }

    /// Degradado perpendicular a una línea de `width` px, en una banda de `width + 2·extent` con la línea en medio
    /// (simétrico; los extremos, transparentes).
    public static func lineStops(width: Double = 1, radius: Double, opacity: Double, steps: Int = 4) -> [Stop] {
        let total = lineExtent(radius)
        guard total > 0, opacity > 0, width > 0, steps > 0 else { return [] }
        let band = width + 2 * total
        let half = (0...steps).map { k in
            let d = total * Double(k) / Double(steps)          // (desde el borde de la línea hacia fuera)
            return (d, k == steps ? 0 : opacity * line(d + width / 2, radius: radius, width: width))
        }
        return half.reversed().map { Stop(offset: (total - $0.0) / band, alpha: $0.1) }
            + half.map { Stop(offset: (total + width + $0.0) / band, alpha: $0.1) }
    }
}
