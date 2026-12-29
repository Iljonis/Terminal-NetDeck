import AppKit
import NetDeckCore
import SwiftUI
import UniformTypeIdentifiers

extension Theme {
    /// La letra de las terminales del tema (para tamaños, permisos y rutas).
    func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        if let f = Fonts.firstInstalled(fonts) { return .custom(f, size: size).weight(weight) }
        return .system(size: size, weight: weight, design: .monospaced)
    }
}

extension UTType {
    /// Lo que se arrastra dentro de un explorador para moverlo (sólo dentro de la app: ni el Finder ni las terminales
    /// lo reciben).
    static let netdeckEntries = UTType(exportedAs: "io.netdeck.terminal.remote-entries")
}

/// Filas arrastradas: de qué explorador y qué rutas.
struct EntryDrag: Codable {
    let browser: UUID
    let paths: [String]

    /// El explorador del que sale lo que se está arrastrando (para decir «mover» o «copiar» antes de soltar).
    @MainActor static var source: UUID?

    @MainActor static func provider(_ browser: RemoteBrowser, _ entry: RemoteEntry) -> NSItemProvider {
        source = browser.id
        let paths = browser.selection.contains(entry.path) ? browser.selectedEntries.map(\.path) : [entry.path]
        let data = (try? JSONEncoder().encode(EntryDrag(browser: browser.id, paths: paths))) ?? Data()
        let p = NSItemProvider()
        p.registerDataRepresentation(forTypeIdentifier: UTType.netdeckEntries.identifier, visibility: .ownProcess) { done in
            done(data, nil)
            return nil
        }
        p.suggestedName = paths.count == 1 ? RemotePath.name(paths[0]) : L("\(paths.count) elementos")
        return p
    }

    /// Soltado en `dir` de `browser`: se mueve si viene de ese mismo explorador; si viene de otro (el otro panel u otra
    /// pestaña), se copia (`RemoteBrowser.send`).
    @MainActor static func drop(_ providers: [NSItemProvider], on browser: RemoteBrowser, to dir: String) -> Bool {
        guard let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.netdeckEntries.identifier) })
        else { return false }
        Task { @MainActor in
            guard let data = try? await p.loadItem(forTypeIdentifier: UTType.netdeckEntries.identifier) as? Data,
                  let drag = try? JSONDecoder().decode(EntryDrag.self, from: data) else { return }
            if drag.browser == browser.id {
                let known = browser.rows.map(\.entry)
                browser.move(drag.paths.compactMap { path in known.first { $0.path == path } }, to: dir)
            } else if let model = browser.model,
                      let from = model.core.everyBrowser.first(where: { $0.id == drag.browser && $0.state == .connected }) {
                let known = from.rows.map(\.entry)
                from.send(drag.paths.compactMap { path in known.first { $0.path == path } }, to: browser, dir: dir, asking: browser)
            }
        }
        return true
    }
}

/// «Vista gráfica / Consola»: arriba del explorador y de la consola sftp de la pestaña.
struct RemoteModeSwitch: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    let session: TerminalSession
    /// Sólo los iconos (sus nombres, en la ayuda): cuando no cabe con letras.
    var icons = false

    var body: some View {
        HStack(spacing: 0) {
            segment(L("Vista gráfica"), icon: "folder.fill", on: !session.showConsole) { model.setConsole(false, in: session) }
                .help(icons ? L("Vista gráfica") : "")
            segment(L("Consola"), icon: "terminal.fill", on: session.showConsole) { model.setConsole(true, in: session) }
                .disabled(!SFTPPanel.offersConsole(session.route))
                .help(SFTPPanel.offersConsole(session.route) ? L("La consola sftp de siempre (put, get, ls…)")
                                                       : L("FTP no tiene consola: macOS no trae cliente"))
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: (t.corner ?? 6) + 2).fill(SwiftUI.Color(t.background.opaque).opacity(0.6)))
        .overlay(RoundedRectangle(cornerRadius: (t.corner ?? 6) + 2).strokeBorder(SwiftUI.Color(t.accent).opacity(0.3)))
    }

    private func segment(_ title: String, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                if !icons { Text(title).font(t.ui(11, .semibold)).lineLimit(1) }
            }
            .foregroundStyle(SwiftUI.Color(on ? t.accent.readable : t.text))
            .padding(.horizontal, 10).frame(height: 22)
            .background(RoundedRectangle(cornerRadius: t.corner ?? 6).fill(SwiftUI.Color(t.accent).opacity(on ? 1 : 0)))
            .shadow(color: SwiftUI.Color(t.accent).opacity(on ? 0.5 : 0), radius: t.glow(5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

/// Barra fina encima de la consola sftp: volver a la vista gráfica.
struct RemoteConsoleBar: View {
    @Environment(\.theme) private var t
    let session: TerminalSession

    var body: some View {
        HStack {
            RemoteModeSwitch(session: session)
            Spacer()
            Text(L("sftp> put · get · ls · cd · help")).font(t.mono(10.5)).foregroundStyle(SwiftUI.Color(t.dim))
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(SwiftUI.Color(t.bar))
        .overlay(alignment: .bottom) { NeonLine(color: t.panel) }
    }
}

/// El explorador gráfico de una pestaña SFTP/FTP (o, `compact`, el estrecho al lado del terminal ssh).
struct RemoteBrowserView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    let session: TerminalSession
    @Bindable var browser: RemoteBrowser
    /// El panel lateral: menos columnas y botones; conecta el panel (no al aparecer) y tiene «Ocultar».
    var compact = false
    var onRetry: (() -> Void)?
    var onClose: (() -> Void)?
    /// Explorador de dos paneles: copiar lo elegido al otro panel (flechas, doble clic y menú). Con él, cada panel
    /// va más estrecho: sin Permisos ni Propietario, y sin Subir ni Descargar en la barra (lo hacen las flechas).
    var copyToOther: (([RemoteEntry]) -> Void)?
    private var twoPane: Bool { copyToOther != nil }
    /// La lista de copias, debajo (en los dos paneles, sólo en el del servidor).
    var showsTransferPanel = true
    /// El botón «Panel local» (en el explorador del servidor): si se ve y cómo se cambia.
    var localPane: (visible: Bool, toggle: () -> Void)?
    @Stored private var editingPath: String?
    /// El ancho de la lista, para quitar columnas antes de aplastar el nombre (ver `ExplorerColumns`). Hasta medirlo,
    /// el de una ventana normal: así no parpadean las columnas al aparecer.
    @Stored private var listWidth = 900.0
    private var columns: ExplorerColumns { .fit(width: listWidth, compact: compact, twoPane: twoPane) }
    /// Lo que quita a las filas la barra de desplazamiento cuando va siempre a la vista (con la flotante, 0): la cabecera lo
    /// deja libre a la derecha y sus columnas caen encima de las de la lista.
    @Stored private var scrollerWidth = 0.0
    @Stored private var showTransfers = true
    /// Lo que se está arrastrando encima de la lista: archivos del Mac (subir) o filas (mover aquí).
    @Stored private var dropping: ListDrop.Kind?

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            NeonLine(color: t.panel)
            switch browser.state {
            case .connected:
                pathBar
                header
                list
            case .connecting, .idle:
                VStack(spacing: 14) {
                    center(icon: "antenna.radiowaves.left.and.right", text: L("Conectando a \(browser.label)…"), busy: true)
                        .frame(maxHeight: 160)
                    if browser.state == .connecting {
                        NeonButton(title: L("Cancelar"), icon: "xmark", tint: t.bad) { browser.cancelConnect() }
                            .keyboardShortcut(.cancelAction)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .needsPassword(let why):
                FTPPasswordPrompt(browser: browser, reason: why)
            case .failed(let why):
                failed(why)
            }
            footer
            if showsTransferPanel, showTransfers, !model.transfers.jobs.isEmpty { TransferPanel() }
        }
        .background(SwiftUI.Color(t.layer))
        .onGeometryChange(for: Double.self) { Double($0.size.width) } action: { listWidth = $0 }
        .overlay { if t.neon { Scanlines().opacity(0.5) } }
        .overlay { if let check = browser.md5 { MD5Panel(browser: browser, check: check) } }
        .onAppear { if !compact { browser.connect() } }
    }

    // MARK: barra de herramientas

    @ViewBuilder private var toolbar: some View {
        let connected = browser.state == .connected
        let sel = browser.selectedEntries
        if compact {
            compactToolbar(connected: connected, sel: sel)
        } else if browser.isLocal {
            localToolbar(connected: connected, sel: sel)
        } else {
            fullToolbar(connected: connected, sel: sel)
        }
    }

    private func fullToolbar(connected: Bool, sel: [RemoteEntry]) -> some View {
        // (en un panel estrecho, como el del servidor con el panel local al lado, sin atrás/adelante ni renombrar: están
        //  en el menú de la fila y en los gestos; así nada se sale de la barra ni tapa las flechas del medio)
        // (y, si tampoco cabe, «Vista gráfica / Consola» sólo con sus iconos y lo demás en «⋯»: siempre se puede pulsar)
        ViewThatFits(in: .horizontal) {
            fullToolbarRow(connected: connected, sel: sel, slim: false)
            fullToolbarRow(connected: connected, sel: sel, slim: true)
            fullToolbarRow(connected: connected, sel: sel, slim: true, icons: true)
            narrowToolbarRow(connected: connected, sel: sel)
            // (en un panel de la vista dividida: «⋯» siempre a la vista, con todo lo demás dentro)
            narrowToolbarRow(connected: connected, sel: sel, tiny: true)
            // (y si ni así, sin el selector: al ocultar el panel local vuelve a caber)
            narrowToolbarRow(connected: connected, sel: sel, tiny: true, modes: false)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(SwiftUI.Color(t.bar))
    }

    private func fullToolbarRow(connected: Bool, sel: [RemoteEntry], slim: Bool, icons: Bool = false) -> some View {
        HStack(spacing: 6) {
            localPaneButton
            RemoteModeSwitch(session: session, icons: icons).fixedSize()
            NeonLine(vertical: true, color: t.panel).frame(height: 20).padding(.horizontal, 2)
            if !slim {
                IconButton(icon: "chevron.left", help: L("Atrás")) { browser.goBack() }.disabled(browser.back.isEmpty)
                IconButton(icon: "chevron.right", help: L("Adelante")) { browser.goForward() }.disabled(browser.forward.isEmpty)
            }
            IconButton(icon: "arrow.up",
                       help: L("Carpeta de arriba")) { browser.goUp() }.disabled(!connected || browser.path == "/")
            IconButton(icon: "house.fill",
                       help: L("Tu carpeta de inicio")) { browser.open(browser.home) }.disabled(!connected)
            IconButton(icon: "arrow.clockwise",
                       help: connected ? L("Actualizar") : L("Reconectar")) { connected ? browser.refresh() : browser.reconnect() }
            NeonLine(vertical: true, color: t.panel).frame(height: 20).padding(.horizontal, 2)
            IconButton(icon: "folder.badge.plus", help: L("Nueva carpeta")) { browser.askNewFolder() }.disabled(!connected)
            if !twoPane {
                IconButton(icon: "square.and.arrow.up",
                           help: L("Subir archivos o carpetas del Mac")) { upload() }.disabled(!connected)
                IconButton(icon: "square.and.arrow.down", help: L("Descargar al Mac")) { download(sel) }.disabled(sel.isEmpty)
                SendToMenu(browser: browser, entries: sel)
            }
            if !slim {
                IconButton(icon: "pencil", help: L("Renombrar")) { if let e = sel.first { browser.askRename(e) } }.disabled(sel.count != 1)
            }
            editButton(sel)
            IconButton(icon: "trash", tint: t.bad, help: L("Borrar")) { browser.askDelete(sel) }.disabled(sel.isEmpty)
            Spacer(minLength: 8)
            SearchField(text: $browser.filter, prompt: L("Filtrar")).frame(minWidth: 110, maxWidth: twoPane ? 150 : 200)
            IconButton(icon: browser.showHidden ? "eye.fill" : "eye.slash", active: browser.showHidden,
                       help: L("Mostrar los archivos ocultos (.algo)")) { browser.showHidden.toggle() }
        }
    }

    @ViewBuilder private var localPaneButton: some View {
        if let localPane {
            IconButton(icon: "sidebar.left", active: localPane.visible,
                       help: localPane.visible ? L("Ocultar el panel local") : L("Panel local: las carpetas del Mac al lado")) { localPane.toggle() }
        }
    }

    /// La barra más estrecha (el servidor con el panel local al lado en una ventana pequeña): lo que no cabe, en «⋯».
    private func narrowToolbarRow(connected: Bool, sel: [RemoteEntry], tiny: Bool = false, modes: Bool = true) -> some View {
        HStack(spacing: 6) {
            localPaneButton
            if modes { RemoteModeSwitch(session: session, icons: true).fixedSize() }
            if !tiny {
                IconButton(icon: "arrow.up",
                           help: L("Carpeta de arriba")) { browser.goUp() }.disabled(!connected || browser.path == "/")
                IconButton(icon: "house.fill",
                           help: L("Tu carpeta de inicio")) { browser.open(browser.home) }.disabled(!connected)
                IconButton(icon: "arrow.clockwise",
                           help: connected ? L("Actualizar") : L("Reconectar")) { connected ? browser.refresh() : browser.reconnect() }
                editButton(sel)
                IconButton(icon: "trash", tint: t.bad, help: L("Borrar")) { browser.askDelete(sel) }.disabled(sel.isEmpty)
            }
            moreMenu(connected: connected, sel: sel, copies: !twoPane, all: tiny)
            Spacer(minLength: 0)
        }
        // (sin el campo a la vista, un filtro puesto escondería archivos sin decirlo)
        .onAppear { browser.filter = "" }
    }

    /// «⋯»: lo que no está en la barra. `copies`: también subir, descargar y enviar (con dos paneles, van con las flechas).
    /// `all`: también navegar, borrar y editar (en el panel local, ver en el Finder): la barra más estrecha.
    private func moreMenu(connected: Bool, sel: [RemoteEntry], copies: Bool = false, all: Bool = false) -> some View {
        IconMenu(icon: "ellipsis", help: L("Más")) {
            if all {
                Button { browser.goBack() } label: { Label(L("Atrás"), systemImage: "chevron.left") }.disabled(browser.back.isEmpty)
                Button { browser.goUp() } label: { Label(L("Carpeta de arriba"), systemImage: "arrow.up") }.disabled(!connected || browser.path == "/")
                Button { browser.open(browser.home) } label: { Label(L("Tu carpeta de inicio"), systemImage: "house") }.disabled(!connected)
                Button { connected ? browser.refresh() : browser.reconnect() } label: {
                    Label(connected ? L("Actualizar") : L("Reconectar"), systemImage: "arrow.clockwise")
                }
                MenuDivider()
            }
            Button { browser.askNewFolder() } label: { Label(L("Nueva carpeta…"), systemImage: "folder.badge.plus") }.disabled(!connected)
            if copies {
                Button { upload() } label: { Label(L("Subir aquí…"), systemImage: "square.and.arrow.up") }.disabled(!connected)
                Button { download(sel) } label: { Label(L("Descargar…"), systemImage: "square.and.arrow.down") }.disabled(sel.isEmpty)
            }
            Button { if let e = sel.first { browser.askRename(e) } } label: { Label(L("Renombrar…"), systemImage: "pencil") }.disabled(sel.count != 1)
            Button { browser.showHidden.toggle() } label: {
                Label(browser.showHidden ? L("Esconder los ocultos") : L("Mostrar los ocultos"), systemImage: browser.showHidden ? "eye.slash" : "eye")
            }
            if all {
                if browser.isLocal {
                    Button { revealInFinder(sel) } label: { Label(L("Mostrar en el Finder"), systemImage: "macwindow") }.disabled(!connected)
                } else {
                    let one = sel.count == 1 ? sel[0] : nil
                    Button { if let one { browser.edits?.edit(one) } } label: { Label(L("Editar…"), systemImage: "square.and.pencil") }
                        .disabled(!connected || !(one.map(RemoteEdits.canEdit) ?? false))
                }
                Button(role: .destructive) { browser.askDelete(sel) } label: {
                    Label(browser.isLocal ? L("Llevar a la Papelera") : L("Borrar…"), systemImage: "trash")
                }
                .disabled(sel.isEmpty)
            }
            if copies || compact {
                MenuDivider()
                SendToItems(browser: browser, entries: sel)
            }
        }
    }

    /// La del panel local (las carpetas del Mac): navegar y ordenar; subir y bajar van con las flechas del medio.
    private func localToolbar(connected: Bool, sel: [RemoteEntry]) -> some View {
        ViewThatFits(in: .horizontal) {
            localToolbarRow(connected: connected, sel: sel, narrow: false)
            localToolbarRow(connected: connected, sel: sel, narrow: true).onAppear { browser.filter = "" }
            // (en la vista dividida: todo en «⋯», como la del servidor)
            HStack(spacing: 6) {
                IconButton(icon: "arrow.up",
                           help: L("Carpeta de arriba")) { browser.goUp() }.disabled(!connected || browser.path == "/")
                moreMenu(connected: connected, sel: sel, all: true)
                Spacer(minLength: 0)
            }
            .onAppear { browser.filter = "" }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(SwiftUI.Color(t.bar))
    }

    private func localToolbarRow(connected: Bool, sel: [RemoteEntry], narrow: Bool) -> some View {
        HStack(spacing: 6) {
            IconButton(icon: "chevron.left", help: L("Atrás")) { browser.goBack() }.disabled(browser.back.isEmpty)
            if !narrow {
                IconButton(icon: "chevron.right", help: L("Adelante")) { browser.goForward() }.disabled(browser.forward.isEmpty)
            }
            IconButton(icon: "arrow.up",
                       help: L("Carpeta de arriba")) { browser.goUp() }.disabled(!connected || browser.path == "/")
            IconButton(icon: "house.fill",
                       help: L("Tu carpeta de inicio")) { browser.open(browser.home) }.disabled(!connected)
            IconButton(icon: "arrow.clockwise", help: L("Actualizar")) { browser.refresh() }
            if !narrow {
                NeonLine(vertical: true, color: t.panel).frame(height: 20).padding(.horizontal, 2)
                IconButton(icon: "folder.badge.plus", help: L("Nueva carpeta")) { browser.askNewFolder() }.disabled(!connected)
                IconButton(icon: "pencil", help: L("Renombrar")) { if let e = sel.first { browser.askRename(e) } }.disabled(sel.count != 1)
            }
            IconButton(icon: "trash", tint: t.bad, help: L("Llevar a la Papelera")) { browser.askDelete(sel) }.disabled(sel.isEmpty)
            IconButton(icon: "macwindow", help: L("Mostrar en el Finder")) { revealInFinder(sel) }.disabled(!connected)
            if narrow { moreMenu(connected: connected, sel: sel) }
            Spacer(minLength: narrow ? 0 : 8)
            if !narrow {
                SearchField(text: $browser.filter, prompt: L("Filtrar")).frame(minWidth: 110, maxWidth: 150)
                IconButton(icon: browser.showHidden ? "eye.fill" : "eye.slash", active: browser.showHidden,
                           help: L("Mostrar los archivos ocultos (.algo)")) { browser.showHidden.toggle() }
            }
        }
    }

    /// La del panel lateral: lo de cada día a la vista y el resto en «⋯».
    private func compactToolbar(connected: Bool, sel: [RemoteEntry]) -> some View {
        HStack(spacing: 3) {
            IconButton(icon: "chevron.left", help: L("Atrás")) { browser.goBack() }.disabled(browser.back.isEmpty)
            IconButton(icon: "arrow.up",
                       help: L("Carpeta de arriba")) { browser.goUp() }.disabled(!connected || browser.path == "/")
            IconButton(icon: "house.fill",
                       help: L("Tu carpeta de inicio")) { browser.open(browser.home) }.disabled(!connected)
            IconButton(icon: "arrow.clockwise",
                       help: connected ? L("Actualizar") : L("Reconectar")) { connected ? browser.refresh() : (onRetry ?? browser.reconnect)() }
            IconButton(icon: "square.and.arrow.up",
                       help: L("Subir archivos o carpetas del Mac")) { upload() }.disabled(!connected)
            IconButton(icon: "square.and.arrow.down", help: L("Descargar al Mac")) { download(sel) }.disabled(sel.isEmpty)
            editButton(sel)
            IconButton(icon: "trash", tint: t.bad, help: L("Borrar")) { browser.askDelete(sel) }.disabled(sel.isEmpty)
            moreMenu(connected: connected, sel: sel)
            Spacer(minLength: 2)
            IconButton(icon: "sidebar.right", help: L("Ocultar el explorador (⇧⌘B)")) { onClose?() }
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        .background(SwiftUI.Color(t.bar))
    }

    /// «Editar»: un archivo de texto en tu editor; al guardarlo se sube (si el servidor no lo ha cambiado entretanto).
    private func editButton(_ sel: [RemoteEntry]) -> some View {
        let one = sel.count == 1 ? sel[0] : nil
        return IconButton(icon: "square.and.pencil",
                          help: L("Editar en tu editor de texto: al guardar se sube al servidor")) { if let one { browser.edits?.edit(one) } }
            .disabled(!(one.map(RemoteEdits.canEdit) ?? false) || browser.state != .connected)
    }

    // MARK: ruta

    private var pathBar: some View {
        HStack(spacing: 2) {
            Image(systemName: browser.isLocal ? "desktopcomputer" : browser.isFTP ? "externaldrive.connected.to.line.below" : "lock.fill")
                .font(.system(size: 10)).foregroundStyle(SwiftUI.Color(browser.isLocal ? t.accent2 : browser.isFTP ? t.warning : t.good))
                .help(browser.isLocal ? browser.label : browser.isFTP ? L("FTP: sin cifrar") : L("SFTP: cifrado (ssh)"))
                .padding(.trailing, 4)
            if let p = editingPath {
                TextField("", text: Binding(get: { p }, set: { editingPath = $0 }))
                    .textFieldStyle(.plain).font(t.mono(12)).foregroundStyle(SwiftUI.Color(t.text))
                    .onSubmit {
                        let dest = p.trimmingCharacters(in: .whitespaces)
                        editingPath = nil
                        if dest.hasPrefix("/") { browser.open(dest) }
                    }
                    .onExitCommand { editingPath = nil }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 1) {
                        ForEach(Array(RemotePath.breadcrumbs(browser.path).enumerated()), id: \.offset) { i, c in
                            if i > 1 { Text("/").font(t.mono(12)).foregroundStyle(SwiftUI.Color(t.dim)) }
                            Crumb(title: c.name, last: c.path == browser.path) { browser.open(c.path) }
                                .onDrop(of: [.netdeckEntries], isTargeted: nil) { EntryDrag.drop($0, on: browser, to: c.path) }
                        }
                    }
                }
                Spacer(minLength: 4)
                IconButton(icon: "character.cursor.ibeam", help: L("Escribir la ruta")) { editingPath = browser.path }
                IconButton(icon: "doc.on.doc", help: L("Copiar la ruta")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(browser.path, forType: .string)
                }
            }
        }
        .padding(.horizontal, 10).frame(height: 32)
        .background(SwiftUI.Color(t.panel).opacity(0.35))
    }

    // MARK: lista

    private var header: some View {
        HStack(spacing: 0) {
            column(L("Nombre"), .name).frame(maxWidth: .infinity, alignment: .leading)
            if columns.size { column(L("Tamaño"), .size, trailing: true).frame(width: compact ? 70 : 90, alignment: .trailing) }
            if columns.permissions {
                column(L("Permisos"), .permissions).frame(width: 104, alignment: .leading).padding(.leading, 14)
                Text(L("Propietario").uppercased()).frame(width: 130, alignment: .leading)
            }
            if columns.modified {
                column(L("Modificado"), .modified).frame(width: 136, alignment: .leading).padding(.leading, columns.permissions ? 0 : ExplorerColumns.modifiedGap)
            }
        }
        .font(t.ui(10, .bold)).tracking(t.tracking / 2)
        .foregroundStyle(SwiftUI.Color(t.accent2))
        .padding(.horizontal, 10).padding(.trailing, scrollerWidth).frame(height: 24)
        .background(SwiftUI.Color(t.bar).opacity(0.8))
        .overlay(alignment: .bottom) { NeonLine(color: t.accent2) }
    }

    private func column(_ title: String, _ k: RemoteBrowser.SortKey, trailing: Bool = false) -> some View {
        Button { browser.sort(by: k) } label: {
            HStack(spacing: 3) {
                Text(title.uppercased())
                if browser.sortKey == k { Image(systemName: browser.ascending ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .black)) }
            }
        }
        .buttonStyle(.plain)
    }

    private var list: some View {
        let rows = browser.rows
        return ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.entry.path) { i, r in
                    EntryRow(browser: browser, entry: r.entry, depth: r.depth, odd: i % 2 == 1, compact: compact,
                             columns: columns, open: { activate(r.entry) })
                        .themedContextMenu { rowMenu(r.entry) }
                }
                if rows.isEmpty {
                    Text(browser.filter.isEmpty ? L("Carpeta vacía") : L("Nada coincide con «\(browser.filter)»"))
                        .font(t.ui(12)).foregroundStyle(SwiftUI.Color(t.dim)).padding(30)
                }
            }
        }
        // (contra la propia lista y no contra `listWidth`: en un panel muy estrecho la cabecera ensancha el explorador, y cada
        //  medida agrandaría la siguiente sin fin)
        .onScrollGeometryChange(for: Double.self) { Double($0.containerSize.width - $0.contentSize.width) } action: { _, w in
            scrollerWidth = max(0, w)
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { browser.selection = [] }
        .themedContextMenu { folderMenu }
        .overlay {
            if let dropping {
                RoundedRectangle(cornerRadius: t.corner ?? 6).strokeBorder(SwiftUI.Color(t.accent), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(6)
                    .overlay(Text(dropping == .upload ? L("Suelta para subir a \(browser.shown(browser.path))")
                                  : dropping == .copy ? L("Suelta para copiar a \(browser.shown(browser.path))")
                                  : L("Suelta para mover a \(browser.shown(browser.path))"))
                        .font(t.ui(13, .bold)).foregroundStyle(SwiftUI.Color(t.accent)))
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: browser.isLocal ? [.netdeckEntries] : [.netdeckEntries, .fileURL],
                delegate: ListDrop(browser: browser, kind: $dropping))
    }

    @ViewBuilder private func rowMenu(_ e: RemoteEntry) -> some View {
        let targets = browser.selection.contains(e.path) ? browser.selectedEntries : [e]
        if e.isDirectory {
            Button { browser.open(e.path) } label: { Label(L("Abrir"), systemImage: "folder") }
            Button { browser.toggle(e) } label: {
                Label(browser.expanded.contains(e.path) ? L("Plegar") : L("Desplegar aquí"), systemImage: "list.bullet.indent")
            }
        }
        if let copyToOther {
            Button { copyToOther(targets) } label: {
                Label(browser.isLocal ? L("Subir al servidor") : L("Bajar al panel local"),
                      systemImage: browser.isLocal ? "arrow.right" : "arrow.left")
            }
        }
        if browser.isLocal {
            Button { revealInFinder(targets) } label: { Label(L("Mostrar en el Finder"), systemImage: "macwindow") }
        } else {
            Button { download(targets) } label: { Label(L("Descargar…"), systemImage: "square.and.arrow.down") }
            SendToItems(browser: browser, entries: targets)
        }
        MenuDivider()
        Button { browser.askRename(e) } label: { Label(L("Renombrar…"), systemImage: "pencil") }.disabled(targets.count != 1)
        Button { browser.askMove(targets) } label: { Label(L("Mover a…"), systemImage: "folder.badge.gearshape") }
            .disabled(browser.moving)
        Button {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(targets.map(\.path).joined(separator: "\n"), forType: .string)
        } label: { Label(L("Copiar la ruta"), systemImage: "doc.on.doc") }
        if !e.isDirectory {                          // (el del archivo del clic, aunque haya otros elegidos)
            Button { browser.computeMD5(e) } label: { Label(L("Calcular / ver MD5…"), systemImage: "number.square") }
            if !browser.isLocal {
                Button { browser.edits?.edit(e) } label: { Label(L("Editar…"), systemImage: "square.and.pencil") }
                    .disabled(!RemoteEdits.canEdit(e))
            }
        }
        MenuDivider()
        Button(role: .destructive) { browser.askDelete(targets) } label: {
            Label(browser.isLocal ? L("Llevar a la Papelera") : L("Borrar…"), systemImage: "trash")
        }
    }

    @ViewBuilder private var folderMenu: some View {
        Button { browser.askNewFolder() } label: { Label(L("Nueva carpeta…"), systemImage: "folder.badge.plus") }
        if browser.isLocal {
            Button { revealInFinder([]) } label: { Label(L("Mostrar en el Finder"), systemImage: "macwindow") }
        } else {
            Button { upload() } label: { Label(L("Subir aquí…"), systemImage: "square.and.arrow.up") }
        }
        Button { browser.refresh() } label: { Label(L("Actualizar"), systemImage: "arrow.clockwise") }
        if let url = browser.route.ftpURL {
            MenuDivider()
            Button { NSWorkspace.shared.open(url) } label: { Label(L("Abrir también en el Finder"), systemImage: "macwindow") }
        }
    }

    /// Doble clic: en una carpeta, entrar; en un archivo, al otro panel (con los dos) o a Descargas.
    private func activate(_ e: RemoteEntry) {
        if e.isDirectory { browser.open(e.path) } else if let copyToOther { copyToOther([e]) } else if !browser.isLocal {
            download([e], ask: false)
        }
    }

    /// El panel local: lo elegido (o la carpeta abierta) en el Finder.
    private func revealInFinder(_ list: [RemoteEntry]) {
        if list.isEmpty {
            NSWorkspace.shared.open(URL(fileURLWithPath: browser.path))
        } else {
            NSWorkspace.shared.activateFileViewerSelecting(list.map { URL(fileURLWithPath: $0.path) })
        }
    }

    // MARK: pie

    private var footer: some View {
        HStack(spacing: 12) {
            if let m = browser.message {
                Text(m).foregroundStyle(SwiftUI.Color(t.bad)).lineLimit(1).truncationMode(.middle)
                    .onTapGesture { browser.message = nil }
            } else if browser.state == .connected {
                Text(RemoteBrowser.countText(browser.rows.map(\.entry))).foregroundStyle(SwiftUI.Color(t.dim))
                if !browser.selection.isEmpty {
                    Text(RemoteBrowser.selectedText(browser.selection.count)).foregroundStyle(SwiftUI.Color(t.accent))
                }
            }
            Spacer()
            if !model.transfers.jobs.isEmpty {
                Button { showTransfers.toggle() } label: {
                    Tag(text: L("⇅ TRANSFERENCIAS \(model.transfers.active)/\(model.transfers.jobs.count)"),
                        color: model.transfers.active > 0 ? t.warning : t.accent2)
                }
                .buttonStyle(.plain)
            }
            if !compact { Text(browser.label).foregroundStyle(SwiftUI.Color(t.dim)) }
        }
        .font(t.ui(10.5, .medium))
        .padding(.horizontal, 10).frame(height: 24)
        .background(SwiftUI.Color(t.bar))
        .overlay(alignment: .top) { NeonLine(color: t.panel) }
    }

    private func center(icon: String, text: String, busy: Bool = false) -> some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 34)).foregroundStyle(SwiftUI.Color(t.accent2))
                .shadow(color: SwiftUI.Color(t.accent2).opacity(0.7), radius: t.glow(8))
            if busy { ProgressView().controlSize(.small).tint(SwiftUI.Color(t.accent)) }
            Text(text).font(t.ui(13)).foregroundStyle(SwiftUI.Color(t.text)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func failed(_ why: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "bolt.horizontal.circle").font(.system(size: 34)).foregroundStyle(SwiftUI.Color(t.bad))
                .shadow(color: SwiftUI.Color(t.bad).opacity(0.7), radius: t.glow(8))
            Text(L("No se ha podido conectar")).font(t.ui(14, .bold)).foregroundStyle(SwiftUI.Color(t.text))
            Text(why).font(t.mono(11.5)).foregroundStyle(SwiftUI.Color(t.dim)).multilineTextAlignment(.center)
                .textSelection(.enabled).frame(maxWidth: 560)
            HStack {
                NeonButton(title: L("Reintentar"), icon: "arrow.clockwise", active: true) { (onRetry ?? browser.reconnect)() }
                if compact {
                    NeonButton(title: L("Ocultar"), icon: "sidebar.right") { onClose?() }
                } else if session.route.transport == .sftp {
                    NeonButton(title: L("Abrir la consola"), icon: "terminal.fill", tint: t.accent2) { model.setConsole(true, in: session) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: acciones

    private func download(_ list: [RemoteEntry], ask: Bool = true) {
        guard browser.fs != nil, !list.isEmpty else { return }
        var folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first ?? AppPaths.home
        if ask {
            let p = NSOpenPanel()
            p.canChooseDirectories = true
            p.canChooseFiles = false
            p.canCreateDirectories = true
            p.directoryURL = folder
            p.prompt = L("Descargar aquí")
            p.message = L("¿Dónde guardo \(list.count == 1 ? "«\(list[0].name)»" : L("\(list.count) elementos"))?")
            guard p.runModal() == .OK, let u = p.url else { return }
            folder = u
        }
        browser.download(list, to: folder)
    }

    private func upload() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = true
        p.allowsMultipleSelection = true
        p.prompt = L("Subir")
        p.message = L("Se suben a \(browser.path)")
        guard p.runModal() == .OK else { return }
        browser.upload(p.urls)
    }
}

/// Un trozo de la ruta (clic: ir ahí).
private struct Crumb: View {
    @Environment(\.theme) private var t
    let title: String
    let last: Bool
    let action: () -> Void
    @Stored private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title).font(t.mono(12, last ? .bold : .regular))
                .foregroundStyle(SwiftUI.Color(last ? t.accent : (hover ? t.accent : t.text)))
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(SwiftUI.Color(t.accent).opacity(hover ? 0.12 : 0)))
                .shadow(color: SwiftUI.Color(t.accent).opacity(last ? 0.6 : 0), radius: t.glow(4))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// Una fila: ▸ (carpetas), icono, nombre, tamaño, permisos, dueño y fecha. Clic elige (⌘ suma, ⇧ rango); doble clic
/// entra en la carpeta o descarga el archivo.
private struct EntryRow: View {
    @Environment(\.theme) private var t
    let browser: RemoteBrowser
    let entry: RemoteEntry
    let depth: Int
    let odd: Bool
    var compact = false
    /// Qué columnas caben (las mismas que enseña la cabecera).
    let columns: ExplorerColumns
    let open: () -> Void
    @Stored private var hover = false
    /// Hay filas arrastradas encima de esta carpeta.
    @Stored private var target = false

    var body: some View {
        let selected = browser.selection.contains(entry.path)
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                Group {
                    if entry.isDirectory {
                        Image(systemName: browser.loading.contains(entry.path) ? "hourglass"
                              : (browser.expanded.contains(entry.path) ? "chevron.down" : "chevron.right"))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(SwiftUI.Color(t.dim))
                            .contentShape(Rectangle())
                            .onTapGesture { browser.toggle(entry) }
                    } else {
                        SwiftUI.Color.clear
                    }
                }
                .frame(width: 14)
                Image(systemName: icon).font(.system(size: 12))
                    .foregroundStyle(SwiftUI.Color(iconColor))
                    .shadow(color: SwiftUI.Color(iconColor).opacity(selected ? 0.8 : 0), radius: t.glow(4))
                    .frame(width: 18)
                Text(entry.name).font(t.mono(12, entry.isDirectory ? .semibold : .regular))
                    .foregroundStyle(SwiftUI.Color(selected ? t.accent : (entry.isDirectory ? t.accent2 : t.text)))
                    .lineLimit(1).truncationMode(.middle)
            }
            .padding(.leading, CGFloat(depth) * 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            if columns.size {
                Text(entry.isDirectory ? "—" : entry.size.map(RemoteListing.size) ?? "?")
                    .frame(width: compact ? 70 : 90, alignment: .trailing)
            }
            if columns.permissions {
                Text(entry.permissionString).frame(width: 104, alignment: .leading).padding(.leading, 14)
                    .foregroundStyle(SwiftUI.Color(t.dim))
                Text([entry.owner, entry.group].compactMap { $0 }.joined(separator: ":")).lineLimit(1)
                    .frame(width: 120, alignment: .leading).padding(.trailing, 10).foregroundStyle(SwiftUI.Color(t.dim))
            }
            if columns.modified {
                Text(entry.modified.map { Self.date.string(from: $0) } ?? "").frame(width: 136, alignment: .leading)
                    .padding(.leading, columns.permissions ? 0 : ExplorerColumns.modifiedGap).foregroundStyle(SwiftUI.Color(t.dim))
            }
        }
        .font(t.mono(11.5))
        .foregroundStyle(SwiftUI.Color(t.text))
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(background(selected))
        .overlay(alignment: .leading) {
            Rectangle().fill(SwiftUI.Color(t.accent)).frame(width: 2).opacity(selected ? 1 : 0)
                .shadow(color: SwiftUI.Color(t.accent), radius: t.glow(4))
        }
        .overlay {
            if target, entry.isDirectory {
                RoundedRectangle(cornerRadius: 4).strokeBorder(SwiftUI.Color(t.accent), lineWidth: 1.5).allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .onDrag { EntryDrag.provider(browser, entry) }
        // (en una carpeta: dentro; en un archivo: a la carpeta en la que está, como en el Finder)
        .onDrop(of: [.netdeckEntries], isTargeted: $target) {
            EntryDrag.drop($0, on: browser, to: entry.isDirectory ? entry.path : RemotePath.parent(entry.path))
        }
        .gesture(TapGesture(count: 2).onEnded { open() })
        .simultaneousGesture(TapGesture().onEnded { select() })
        .help(browser.shown(entry.path))
    }

    private func background(_ selected: Bool) -> SwiftUI.Color {
        if selected { return SwiftUI.Color(t.accent).opacity(0.16) }
        if hover { return SwiftUI.Color(t.accent).opacity(0.07) }
        return odd ? SwiftUI.Color(t.panel).opacity(0.18) : .clear
    }

    private var icon: String {
        switch RemoteListing.icon(for: entry) {       // (el tipo lo decide el núcleo, igual que en Windows)
        case .folder: "folder.fill"
        case .folderLink: "folder.badge.questionmark"
        case .link: "link"
        case .other: "questionmark.square.dashed"
        case .text: "doc.text"
        case .archive: "shippingbox.fill"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .file: "doc"
        }
    }

    private var iconColor: RGB {
        switch entry.kind {
        case .directory: t.accent2
        case .link: t.special
        case .other: t.dim
        case .file: t.good
        }
    }

    private func select() {
        let mods = NSEvent.modifierFlags
        var s = RemoteSelection(browser.selection, anchor: browser.anchor)
        s.click(entry.path, rows: browser.rows.map(\.entry.path), adding: mods.contains(.command), extending: mods.contains(.shift))
        (browser.selection, browser.anchor) = (s.paths, s.anchor)
    }

    static let date: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()
}

/// Soltar encima de la lista: archivos del Mac se suben a la carpeta abierta; filas del explorador se mueven a ella.
private struct ListDrop: DropDelegate {
    enum Kind { case upload, move, copy }

    let browser: RemoteBrowser
    @Binding var kind: Kind?

    func dropEntered(info: DropInfo) {
        guard info.hasItemsConforming(to: [.netdeckEntries]) else { kind = .upload; return }
        kind = EntryDrag.source == browser.id ? .move : .copy
    }

    func dropExited(info: DropInfo) { kind = nil }

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.netdeckEntries, .fileURL]) }

    func performDrop(info: DropInfo) -> Bool {
        kind = nil
        if info.hasItemsConforming(to: [.netdeckEntries]) {
            return EntryDrag.drop(info.itemProviders(for: [.netdeckEntries]), on: browser, to: browser.path)
        }
        let providers = info.itemProviders(for: [.fileURL])
        Task { @MainActor in
            var urls: [URL] = []
            for p in providers {
                if let u = try? await p.loadItem(forTypeIdentifier: UTType.fileURL.identifier) as? Data,
                   let url = URL(dataRepresentation: u, relativeTo: nil), url.isFileURL { urls.append(url) }
            }
            if !urls.isEmpty { browser.upload(urls) }
        }
        return true
    }
}

/// «Enviar a…»: los otros exploradores abiertos (SFTP o FTP), a la carpeta en la que estén. Se copia de servidor a
/// servidor en memoria, sin pasar por el disco del Mac.
private struct SendToMenu: View {
    @Environment(\.theme) private var t
    let browser: RemoteBrowser
    let entries: [RemoteEntry]

    var body: some View {
        ThemedMenu {
            SendToItems(browser: browser, entries: entries)
        } label: {
            NeonLabel(title: L("Enviar a…"), icon: "arrow.left.arrow.right", tint: t.accent2)
        }
        .disabled(entries.isEmpty)
        .opacity(entries.isEmpty ? 0.5 : 1)
        .help(L("Copiar directamente a otro servidor abierto (en memoria, sin pasar por el disco del Mac)"))
    }
}

private struct SendToItems: View {
    @Environment(AppModel.self) private var model
    let browser: RemoteBrowser
    let entries: [RemoteEntry]

    var body: some View {
        let others = model.allBrowsers.filter { $0.1 !== browser && $0.1.state == .connected }
        MenuHeader(title: L("Enviar a otro servidor"))
        if others.isEmpty {
            Text(L("Abre otra pestaña SFTP o FTP y conéctala")).font(.caption).foregroundStyle(.secondary)
                .padding(.horizontal, 10).padding(.bottom, 4)
        }
        ForEach(others, id: \.0.id) { s, b in
            Button { browser.send(entries, to: b) } label: {
                Label("\(s.title) → \(b.path)", systemImage: b.isFTP ? "externaldrive.connected.to.line.below" : "server.rack")
            }
        }
    }
}

/// FTP: la contraseña (no había una guardada que valiera o la contraseña automática está apagada).
private struct FTPPasswordPrompt: View {
    @Environment(\.theme) private var t
    let browser: RemoteBrowser
    let reason: String?
    @Stored private var password = ""
    @Stored private var save = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "key.fill").font(.system(size: 20)).foregroundStyle(SwiftUI.Color(t.warning))
                    .shadow(color: SwiftUI.Color(t.warning).opacity(0.7), radius: t.glow(6))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Contraseña de \(browser.user)@\(browser.route.target.host)")).font(t.ui(14, .bold))
                        .foregroundStyle(SwiftUI.Color(t.text))
                    Text(L("FTP no va cifrado: la contraseña viaja tal cual por la red.")).font(t.ui(11))
                        .foregroundStyle(SwiftUI.Color(t.warning))
                }
            }
            if let reason { Text(reason).font(t.ui(11.5)).foregroundStyle(SwiftUI.Color(t.bad)) }
            SecureField(L("Contraseña"), text: $password)
                .textFieldStyle(.plain).font(t.mono(13)).foregroundStyle(SwiftUI.Color(t.text))
                .padding(.horizontal, 8).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: t.corner ?? 5).fill(SwiftUI.Color(t.background.opaque)))
                .overlay(RoundedRectangle(cornerRadius: t.corner ?? 5).strokeBorder(SwiftUI.Color(t.accent).opacity(focused ? 0.8 : 0.3)))
                .focused($focused)
                .onSubmit(go)
            Toggle(L("Guardarla en el Llavero como «\(browser.saveTarget.account)»"), isOn: $save)
                .toggleStyle(.themedCheckbox).font(t.ui(11.5)).foregroundStyle(SwiftUI.Color(t.text))
            HStack {
                Spacer()
                NeonButton(title: L("Conectar"), icon: "bolt.horizontal.fill", active: true, action: go)
                    .disabled(password.isEmpty)
            }
        }
        .padding(20)
        .frame(maxWidth: 440)
        .background(RoundedRectangle(cornerRadius: t.corner ?? 8).fill(SwiftUI.Color(t.bar.opaque)))
        .overlay(RoundedRectangle(cornerRadius: t.corner ?? 8).strokeBorder(SwiftUI.Color(t.accent).opacity(0.4)))
        .shadow(color: SwiftUI.Color(t.accent).opacity(0.3), radius: t.glow(12))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { focused = true }
    }

    private func go() {
        guard !password.isEmpty else { return }
        let pw = password
        password = ""
        browser.connectFTP(password: pw, save: save ? browser.saveTarget : nil)
    }
}

/// «Calcular / ver MD5»: el MD5 de un archivo del servidor, para copiarlo o compararlo con uno conocido (el de la web
/// del fabricante, el de `verify /md5` en el equipo…) antes o después de pasarlo de un servidor a otro.
private struct MD5Panel: View {
    @Environment(\.theme) private var t
    let browser: RemoteBrowser
    @Bindable var check: MD5Check
    @Stored private var copied = false
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            SwiftUI.Color.black.opacity(0.35).ignoresSafeArea().onTapGesture { browser.closeMD5() }
            panel
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "number.square.fill").font(.system(size: 20)).foregroundStyle(SwiftUI.Color(t.accent))
                    .shadow(color: SwiftUI.Color(t.accent).opacity(0.7), radius: t.glow(6))
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("MD5 de «\(check.entry.name)»")).font(t.ui(14, .bold)).foregroundStyle(SwiftUI.Color(t.text))
                        .lineLimit(1).truncationMode(.middle)
                    Text(browser.shown(check.entry.path) + (check.entry.size.map { " · " + RemoteListing.size($0) } ?? ""))
                        .font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim)).lineLimit(1).truncationMode(.middle)
                }
            }
            result
            if check.hash != nil { compare }
            HStack {
                Spacer()
                NeonButton(title: check.hash == nil ? L("Cancelar") : L("Cerrar"), icon: "xmark") { browser.closeMD5() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(maxWidth: 480)
        .background(RoundedRectangle(cornerRadius: t.corner ?? 8).fill(SwiftUI.Color(t.bar.opaque)))
        .overlay(RoundedRectangle(cornerRadius: t.corner ?? 8).strokeBorder(SwiftUI.Color(t.accent).opacity(0.4)))
        .shadow(color: SwiftUI.Color(t.accent).opacity(0.3), radius: t.glow(12))
    }

    @ViewBuilder private var result: some View {
        switch check.state {
        case .computing:
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Leyendo del servidor… \(RemoteListing.size(check.read))"))
                    .font(t.ui(11.5)).foregroundStyle(SwiftUI.Color(t.dim))
                NeonProgress(fraction: check.fraction ?? 0, color: t.accent)
            }
        case .done(let hash):
            HStack(spacing: 8) {
                Text(hash).font(t.mono(14)).foregroundStyle(SwiftUI.Color(t.text)).textSelection(.enabled)
                    .padding(.horizontal, 8).padding(.vertical, 4).frame(minHeight: 30)       // (entero, en varias líneas si no cabe)
                    .background(RoundedRectangle(cornerRadius: t.corner ?? 5).fill(SwiftUI.Color(t.background.opaque)))
                Spacer(minLength: 0)
                NeonButton(title: copied ? L("Copiado") : L("Copiar MD5"), icon: copied ? "checkmark" : "doc.on.doc",
                           active: copied) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(hash, forType: .string)
                    copied = true
                }
            }
        case .failed(let why):
            Text("✗ \(why)").font(t.ui(11.5)).foregroundStyle(SwiftUI.Color(t.bad))
        }
    }

    private var compare: some View {
        let verdict = check.matches
        let tint = verdict.map { $0 ? t.good : t.bad } ?? t.accent
        return VStack(alignment: .leading, spacing: 6) {
            Text(L("Comparar con MD5 conocido")).font(t.ui(11.5, .bold)).foregroundStyle(SwiftUI.Color(t.text))
            HStack(spacing: 8) {
                TextField(L("Pega el MD5 (o la línea de md5sum / verify /md5)"), text: $check.expected)
                    .textFieldStyle(.plain).font(t.mono(13)).foregroundStyle(SwiftUI.Color(t.text))
                    .padding(.horizontal, 8).frame(height: 30)
                    .background(RoundedRectangle(cornerRadius: t.corner ?? 5).fill(SwiftUI.Color(t.background.opaque)))
                    .overlay(RoundedRectangle(cornerRadius: t.corner ?? 5)
                        .strokeBorder(SwiftUI.Color(tint).opacity(verdict == nil ? (focused ? 0.8 : 0.3) : 0.9), lineWidth: verdict == nil ? 1 : 2))
                    .focused($focused)
                if let verdict {
                    Image(systemName: verdict ? "checkmark.seal.fill" : "xmark.octagon.fill")
                        .font(.system(size: 20)).foregroundStyle(SwiftUI.Color(tint))
                        .shadow(color: SwiftUI.Color(tint).opacity(0.7), radius: t.glow(6))
                }
            }
            Group {
                switch verdict {
                case true?: Text(L("✓ Coincide: el archivo es idéntico"))
                case false?: Text(L("✗ No coincide: el archivo no es el esperado"))
                case nil: Text(check.expected.isEmpty ? L("Pega un MD5 para comprobar el archivo") : L("No hay un MD5 (32 caracteres hexadecimales) en lo pegado"))
                }
            }
            .font(t.ui(11.5, verdict == nil ? .regular : .bold))
            .foregroundStyle(SwiftUI.Color(verdict == nil ? t.dim : tint))
        }
        .onAppear { focused = true }
    }
}

/// Las copias en curso y las últimas (de todas las pestañas).
struct TransferPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L("TRANSFERENCIAS")).font(t.ui(10, .heavy)).tracking(t.tracking).foregroundStyle(SwiftUI.Color(t.accent))
                Text(L("servidor ↔ servidor en memoria · sin pasar por el disco del Mac")).font(t.ui(10)).foregroundStyle(SwiftUI.Color(t.dim))
                    .layoutPriority(-1)                             // (si no cabe todo, cede la nota y no los botones)
                Spacer()
                Toggle(L("Comprobar MD5"), isOn: Binding(get: { model.settings.verifyTransfers },
                                                         set: { model.settings.verifyTransfers = $0 }))
                    .toggleStyle(.checkbox).font(t.ui(10.5))
                    .help(L("Al acabar cada archivo se vuelve a leer del destino y su MD5 tiene que ser el de lo leído del origen; si no, no se guarda. Con destino remoto tarda más (se lee dos veces)."))
                Button(L("Quitar las acabadas")) { model.transfers.clearFinished() }
                    .buttonStyle(.plain).font(t.ui(10.5, .semibold)).foregroundStyle(SwiftUI.Color(t.accent2))
            }
            .padding(.horizontal, 10).frame(height: 24)
            ScrollView {
                VStack(spacing: 2) { ForEach(model.transfers.jobs) { TransferRow(job: $0) } }
                    .padding(.horizontal, 8).padding(.bottom, 6)
            }
            .frame(maxHeight: 130)
        }
        .background(SwiftUI.Color(t.bar))
        .overlay(alignment: .top) { NeonLine(color: t.accent2) }
    }
}

private struct TransferRow: View {
    @Environment(\.theme) private var t
    let job: TransferJob

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(SwiftUI.Color(color)).frame(width: 16)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(job.title).font(t.mono(11.5, .semibold)).foregroundStyle(SwiftUI.Color(t.text)).lineLimit(1)
                    Text("\(job.from) → \(job.to)").font(t.ui(10)).foregroundStyle(SwiftUI.Color(t.dim))
                        .lineLimit(1).truncationMode(.middle)
                }
                NeonProgress(fraction: job.status.bar, color: color)
            }
            // (170 como mucho y no fijos: en un panel estrecho ensanchaba el explorador y sacaba las flechas del medio)
            Text(detail).font(t.mono(10.5)).foregroundStyle(SwiftUI.Color(color)).frame(maxWidth: 170, alignment: .trailing)
                .lineLimit(1).truncationMode(.middle)
            if !job.finished {
                IconButton(icon: "xmark", tint: t.bad, help: L("Cancelar")) { job.cancel() }
            }
        }
        .padding(.vertical, 3)
        .help(failure ?? "")
    }

    private var failure: String? { job.state.failure }

    private var detail: String { job.status.detail() }

    private var icon: String {
        switch job.state {
        case .queued, .running: "arrow.left.arrow.right"
        case .done: "checkmark.circle.fill"
        case .failed: "xmark.octagon.fill"
        case .cancelled: "stop.circle"
        }
    }

    private var color: RGB {
        switch job.state {
        case .queued, .running: t.accent
        case .done: t.good
        case .failed: t.bad
        case .cancelled: t.dim
        }
    }
}

/// Barra de progreso con la temática (brillo de neón en los temas de NetDeck).
struct NeonProgress: View {
    @Environment(\.theme) private var t
    let fraction: Double
    let color: RGB

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2).fill(SwiftUI.Color(t.panel).opacity(0.7))
                RoundedRectangle(cornerRadius: 2).fill(SwiftUI.Color(color))
                    .frame(width: max(2, g.size.width * min(1, max(0, fraction))))
                    .shadow(color: SwiftUI.Color(color).opacity(0.8), radius: t.glow(4))
            }
        }
        .frame(height: 4)
        .animation(.linear(duration: 0.2), value: fraction)
    }
}

/// Líneas de barrido tipo CRT (sólo en los temas de neón).
struct Scanlines: View {
    var body: some View {
        Canvas { ctx, size in
            var y = 0.0
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(.black.opacity(0.12)))
                y += 3
            }
        }
        .allowsHitTesting(false)
    }
}
