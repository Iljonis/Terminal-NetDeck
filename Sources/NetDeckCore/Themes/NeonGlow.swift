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

    /// Los aros concéntricos (como mucho `count`, de 1 px o más, sin solaparse) que imitan la sombra de una forma.
    public static func rings(radius: Double, opacity: Double, count: Int = 6) -> [Ring] {
        let total = extent(radius)
        let n = min(count, Int(total))
        guard n > 0, opacity > 0 else { return [] }
        let width = total / Double(n)
        return (0..<n).map { k in
            let inner = Double(k) * width
            return Ring(inner: inner, width: width, alpha: opacity * edge(inner + width / 2, radius: radius))
        }
    }

    /// El halo de `rings` como capas macizas una dentro de otra, de fuera a dentro (Windows: el trazo redondeado de los
    /// píxeles del rótulo): `alpha` es la de cada capa para que, apiladas, den la de su aro.
    public static func layers(radius: Double, opacity: Double, count: Int = 6) -> [Ring] {
        var below = 0.0                                        // (lo que ya dejan las capas de fuera)
        return rings(radius: radius, opacity: opacity, count: count).reversed().map { ring in
            defer { below = ring.alpha }
            return Ring(inner: ring.inner, width: ring.width, alpha: (ring.alpha - below) / (1 - below))
        }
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
