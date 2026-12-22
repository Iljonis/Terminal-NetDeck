import Foundation
import Testing
@testable import NetDeckCore

/// El halo de neón que pintan las dos apps: en qué temas brilla y cómo cae la luz (lo que Windows dibuja con aros y
/// degradados en lugar de la sombra de SwiftUI).
@Suite struct NeonGlowTests {
    /// Brillan el estilo de neón y los de «brillo = sí»; del catálogo, todos menos Liquid Glass y Windows 11 (y sus
    /// versiones claras) y 4Cayetanus (fluent, sobria). «Reducir transparencia» no lo quita.
    @Test func quéTemasBrillan() throws {
        let all = try ThemeTests.catalogThemes()
        let apagados = Set(all.filter { !$0.glows }.map(\.id))
        #expect(apagados == ["4cayetanus", "liquid-glass", "liquid-glass-claro", "windows-11", "windows-11-claro"])
        #expect(all.filter(\.glows).count == all.count - 5)
        #expect(all.allSatisfy { $0.solid.glows == $0.glows })
        var cristal = try #require(all.first { $0.id == "liquid-glass" })
        cristal.glowing = true
        #expect(cristal.glows)
    }

    /// Los aros cubren 3r (σ = r) de píxel en píxel y, puestos unos encima de otros, dan en cada píxel la luz de la
    /// sombra: no más de la mitad del color en el borde, sin saltos y apagada al final.
    @Test func arosComoLaSombra() {
        let aros = NeonGlow.rings(radius: 8, opacity: 0.6)
        #expect(aros.count == 24)
        #expect(aros.allSatisfy { $0.inner == 0 && $0.alpha > 0 && $0.alpha < 1 })
        #expect(zip(aros, aros.dropFirst()).allSatisfy { abs($1.width - $0.width - 1) < 1e-9 })
        let luz = (0..<24).map { pixel in
            1 - aros.filter { $0.width > Double(pixel) + 0.5 }.reduce(1.0) { $0 * (1 - $1.alpha) }
        }
        for (pixel, alfa) in luz.enumerated() {
            #expect(abs(alfa - 0.6 * NeonGlow.edge(Double(pixel) + 0.5, radius: 8)) < 1e-9)
        }
        #expect(zip(luz, luz.dropFirst()).allSatisfy { $1 < $0 && $0 - $1 < 0.04 })     // (se apaga sin escalones)
        #expect(luz[0] < 0.3 && luz[0] > 0.27 && luz[23] < 0.01)
        #expect(NeonGlow.rings(radius: 0, opacity: 0.6).isEmpty)
        #expect(NeonGlow.rings(radius: 3, opacity: 0).isEmpty)
        #expect(NeonGlow.rings(radius: 0.3, opacity: 1).isEmpty)        // (menos de 1 px de halo, 3r: nada)
        #expect(abs(NeonGlow.edge(0, radius: 4) - 0.5) < 1e-9)
    }

    /// El degradado del punto va del centro al borde del halo, sin retroceder, y acaba transparente.
    @Test func degradadoDelPunto() {
        let paradas = NeonGlow.dotStops(diameter: 7, radius: 3, opacity: 0.8)
        #expect(paradas.first == NeonGlow.Stop(offset: 0, alpha: 0.8))
        #expect(paradas.last?.offset == 1 && paradas.last?.alpha == 0)
        #expect(zip(paradas, paradas.dropFirst()).allSatisfy { $0.offset <= $1.offset && $0.alpha >= $1.alpha })
        #expect(abs(paradas[1].offset - 3.5 / 12.5) < 1e-9 && abs(paradas[1].alpha - 0.4) < 1e-9)
        #expect(NeonGlow.dotStops(diameter: 7, radius: 0, opacity: 0.8).isEmpty)
    }

    /// El de la línea es simétrico, con la línea en medio, y tenue como en el Mac (una línea de 1 px da poca luz).
    @Test func degradadoDeLaLinea() {
        let paradas = NeonGlow.lineStops(radius: 3, opacity: 0.6)
        #expect(paradas.count == 10)
        #expect(paradas.first?.offset == 0 && paradas.last?.offset == 1)
        #expect(paradas.first?.alpha == 0 && paradas.last?.alpha == 0)
        for (a, b) in zip(paradas, paradas.reversed()) {
            #expect(abs(a.offset + b.offset - 1) < 1e-9 && a.alpha == b.alpha)
        }
        let pico = paradas.map(\.alpha).max() ?? 0
        #expect(pico > 0.1 && pico < 0.2)
        #expect(NeonGlow.lineStops(radius: 0, opacity: 0.6).isEmpty)
    }
}
