import NetDeckCore
import SwiftUI

/// La pestaña SFTP/FTP con dos paneles, como FileZilla: a la izquierda las carpetas del Mac (el mismo explorador sobre
/// `LocalFileSystem`) y a la derecha el servidor; en medio, ← y → copian lo elegido de un lado al otro. También se
/// copia arrastrando filas de un panel al otro y con doble clic en un archivo. El panel local se oculta con el botón
/// «Panel local» de la barra del servidor (se recuerda para todas las pestañas).
struct TwoPaneBrowser: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    let session: TerminalSession
    let browser: RemoteBrowser

    var body: some View {
        let showLocal = model.core.localPaneVisible
        let toggle = (visible: showLocal, toggle: { model.core.localPaneVisible.toggle() })
        Group {
            if showLocal, let local = session.localBrowser {
                GeometryReader { g in
                    let least = PaneSplit.minimums(usable: g.size.width - 35)      // (34 de las flechas y 1 del separador)
                    HSplitView {
                        RemoteBrowserView(session: session, browser: local, copyToOther: { copy($0, from: local, to: browser) },
                                          showsTransferPanel: false)
                            .frame(minWidth: least.local, idealWidth: 480)
                        HStack(spacing: 0) {
                            arrows(local)
                            RemoteBrowserView(session: session, browser: browser,
                                              copyToOther: { copy($0, from: browser, to: local) }, localPane: toggle)
                        }
                        .frame(minWidth: least.remote + 34)
                    }
                }
            } else {
                RemoteBrowserView(session: session, browser: browser, localPane: toggle)
            }
        }
        .onAppear { if showLocal { model.localBrowser(for: session) } }
        .onChange(of: showLocal) { _, on in if on { model.localBrowser(for: session) } }
    }

    /// → sube lo elegido a la izquierda a la carpeta abierta del servidor; ← baja lo elegido a la derecha.
    private func arrows(_ local: RemoteBrowser) -> some View {
        let ready = local.state == .connected && browser.state == .connected
        return VStack(spacing: 10) {
            Spacer()
            IconButton(icon: "arrow.right", help: L("Subir lo elegido al servidor (a \(browser.path))")) {
                copy(local.selectedEntries, from: local, to: browser)
            }
            .disabled(!ready || local.selection.isEmpty)
            IconButton(icon: "arrow.left", help: L("Bajar lo elegido al Mac (a \(AppPaths.tilde(local.path)))")) {
                copy(browser.selectedEntries, from: browser, to: local)
            }
            .disabled(!ready || browser.selection.isEmpty)
            Spacer()
        }
        .frame(width: 34)
        .background(SwiftUI.Color(t.bar))
        .overlay(alignment: .leading) { NeonLine(vertical: true, color: t.panel) }
        .overlay(alignment: .trailing) { NeonLine(vertical: true, color: t.panel) }
    }

    private func copy(_ entries: [RemoteEntry], from: RemoteBrowser, to: RemoteBrowser) {
        guard from.state == .connected, to.state == .connected else { return }
        from.send(entries, to: to)
    }
}
