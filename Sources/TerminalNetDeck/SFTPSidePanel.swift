import AppKit
import NetDeckCore
import SwiftUI

extension SFTPSidePanel {
    convenience init(key: String, layout: SFTPPanelLayout, model: AppModel, route: ConnectionRoute? = nil) {
        self.init(key: key, layout: layout, host: model, route: route)
    }

    func show(in s: TerminalSession, now: Bool = false) { show(for: s.route, now: now || s.state == .connected) }
}

/// El panel: el separador que se arrastra (con mínimo y máximo) y el explorador en su versión estrecha.
struct SFTPSidePanelView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    let session: TerminalSession
    @Bindable var panel: SFTPSidePanel
    /// El ancho de la pestaña (para dejarle sitio al terminal).
    let available: CGFloat
    @Stored private var dragStart: Double?
    @Stored private var hover = false

    var body: some View {
        HStack(spacing: 0) {
            handle
            content
                .frame(width: CGFloat(SFTPPanelLayout.clamp(panel.width, available: Double(available))))
        }
        .onAppear { if session.state == .connected { panel.terminalLoggedIn(session.route) } }
        .onChange(of: session.state) { if session.state == .connected { panel.terminalLoggedIn(session.route) } }
    }

    private var handle: some View {
        ZStack {
            SwiftUI.Color(t.bar).opacity(0.001)
            NeonLine(vertical: true, color: hover || dragStart != nil ? t.accent : t.panel)
        }
        .frame(width: 6)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        // (el cursor, de SwiftUI: con push/pop en onHover se quedaba pegado si el panel se cerraba con el ratón encima
        // o si salía y entraba sin emparejar)
        .pointerStyle(.columnResize)
        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { v in
                let start = dragStart ?? SFTPPanelLayout.clamp(panel.width, available: Double(available))
                dragStart = start
                panel.width = SFTPPanelLayout.clamp(start - Double(v.translation.width), available: Double(available))
            }
            .onEnded { _ in
                dragStart = nil
                model.rememberPanel(panel)
            })
        .help(L("Arrastra para cambiar el ancho del explorador"))
    }

    @ViewBuilder private var content: some View {
        if let why = panel.unavailable {
            note(icon: "exclamationmark.triangle", text: why, color: t.warning) {
                NeonButton(title: L("Ocultar"), icon: "sidebar.right") { model.toggleSidePanel(session) }
            }
        } else if let b = panel.browser {
            if b.state == .idle {
                note(icon: "hourglass", text: panel.waitingForLogin ? L("El explorador se conecta cuando entre el terminal")
                                                                     : L("Explorador SFTP sin conectar"), color: t.accent2) {
                    HStack {
                        NeonButton(title: L("Conectar ya"), icon: "bolt.fill", active: true) { panel.show(in: session, now: true) }
                        NeonButton(title: L("Ocultar"), icon: "sidebar.right") { model.toggleSidePanel(session) }
                    }
                }
            } else {
                RemoteBrowserView(session: session, browser: b, compact: true,
                                  onRetry: { panel.retry(for: session.route) }, onClose: { model.toggleSidePanel(session) })
            }
        }
    }

    private func note(icon: String, text: String, color: RGB, @ViewBuilder buttons: () -> some View) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 28)).foregroundStyle(SwiftUI.Color(color))
                .shadow(color: SwiftUI.Color(color).opacity(0.7), radius: t.glow(8))
            Text(text).font(t.ui(12.5)).foregroundStyle(SwiftUI.Color(t.text)).multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            buttons()
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SwiftUI.Color(t.layer))
    }
}
