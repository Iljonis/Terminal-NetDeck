import AppKit
import SwiftUI

/// Las animaciones de la app, todas cortas y en un sitio (docs/agentes/propuesta-movimiento.md). Con «Reducir
/// movimiento» (Ajustes del Sistema → Accesibilidad → Pantalla) lo que aparece o se va sólo funde, corto, y lo que se
/// desplaza o cambia de escala no se anima. Nunca se anima la salida del terminal, el cambio de pestaña ni el ancho de
/// un panel que redimensiona el terminal.
enum Motion {
    /// Pulsar (la respuesta llega al bajar el botón; la acción, al soltarlo, como siempre).
    static let press = Animation.easeOut(duration: 0.1)
    /// Pasar el ratón por encima.
    static let hover = Animation.easeOut(duration: 0.12)
    /// Un elemento que cambia de sitio en una fila (reordenar).
    static let swap = Animation.easeInOut(duration: 0.15)
    /// Un aviso o un panel que entra.
    static let enter = Animation.easeOut(duration: 0.2)
    /// Lo que se suelta y vuelve a su sitio: muelle sin rebote (si se vuelve a coger a medias, sigue sin salto).
    static let settle = Animation.spring(duration: 0.25, bounce: 0)
    /// Lo único que queda con «Reducir movimiento»: un fundido corto.
    static let fade = Animation.easeOut(duration: 0.15)

    /// La opción del sistema, para el código que no está en una vista (en las vistas, `accessibilityReduceMotion`).
    @MainActor static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Un desplazamiento o una escala: sin animar con «Reducir movimiento».
    static func move(_ animation: Animation, reduce: Bool) -> Animation? { reduce ? nil : animation }

    /// Algo que aparece o se va: con «Reducir movimiento», el fundido corto.
    static func appear(_ animation: Animation, reduce: Bool) -> Animation { reduce ? fade : animation }
}

extension AnyTransition {
    /// Funde y, además, `moving` (desde dónde viene); con «Reducir movimiento», sólo funde.
    static func netdeck(_ moving: AnyTransition, reduce: Bool) -> AnyTransition {
        reduce ? .opacity : .opacity.combined(with: moving)
    }
}

/// Pulsado de los botones que se usan a menudo (la barra de botones, los iconos de la barra superior): se encogen un
/// poco al bajar el botón. Con «Reducir movimiento», sin escala: se atenúa un poco mientras está pulsado.
struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View { Pressed(configuration: configuration, scale: scale) }

    private struct Pressed: View {
        @Environment(\.accessibilityReduceMotion) private var reduce
        let configuration: Configuration
        let scale: CGFloat

        var body: some View {
            // (la animación sólo para la escala y el atenuado: lo que la acción cambia al soltar, como encender un
            // icono, no se retrasa)
            configuration.label
                .animation(Motion.press) {
                    $0.scaleEffect(configuration.isPressed && !reduce ? scale : 1)
                        .opacity(configuration.isPressed && reduce ? 0.8 : 1)
                }
        }
    }
}
