import NetDeckCore
import SwiftUI

/// El dibujo de un `SessionLogo`, escalado a su rectángulo (relleno «nonzero», el normal).
private nonisolated struct SessionLogoShape: Shape {
    let logo: SessionLogo

    func path(in rect: CGRect) -> Path {
        var p = Path()
        for step in logo.steps {
            switch step {
            case .move(let a): p.move(to: a)
            case .line(let a): p.addLine(to: a)
            case .curve(let c1, let c2, let a): p.addCurve(to: a, control1: c1, control2: c2)
            case .close: p.closeSubpath()
            }
        }
        return p.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 16, y: rect.height / 16))
    }
}

/// El logo de una sesión a `side` puntos; el color, el de `foregroundStyle`. Decorativo (el nombre ya se dice).
struct SessionLogoView: View {
    let logo: SessionLogo
    let side: CGFloat

    var body: some View {
        SessionLogoShape(logo: logo).frame(width: side, height: side).accessibilityHidden(true)
    }
}

/// La rejilla del editor de Sesiones: «A» (automático, vacío) y todos los logos. Con un id desconocido, ninguno marcado.
struct SessionLogoPicker: View {
    @Environment(\.theme) private var t
    @Binding var selection: String
    @Stored private var hover: String?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 30, maximum: 30), spacing: 5)], alignment: .leading, spacing: 5) {
            cell("", name: L("Automático (según la conexión)")) { Text(verbatim: "A").font(t.ui(13, .bold)) }
            ForEach(SessionLogo.allCases) { logo in
                cell(logo.id, name: logo.name) { SessionLogoView(logo: logo, side: 16) }
            }
        }
        .frame(maxWidth: 345, alignment: .leading)              // (10 por fila, como en Windows: caben también en Ajustes)
    }

    private func cell(_ id: String, name: String, @ViewBuilder drawing: () -> some View) -> some View {
        let on = selection == id
        return Button { selection = id } label: {
            drawing()
                .foregroundStyle(SwiftUI.Color(on ? t.accent.readable : t.text))
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 5).fill(SwiftUI.Color(on ? t.accent : t.panel).opacity(on ? 1 : 0.6)))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(SwiftUI.Color(t.accent).opacity(on || hover == id ? 1 : 0.25)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 ? id : (hover == id ? nil : hover) }
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
