import AppKit
import NetDeckCore
import SwiftUI

extension AppModel {
    func macroAccepts(_ s: TerminalSession) -> Bool {
        !s.exited && (!s.route.usesPasswords || s.loggedIn) && !SecretPrompt.asks(s.cursorLine)
            && (s.browser == nil || s.showConsole)
    }

    func reloadWorkspaces() {
        do { workspaces = try WorkspaceLibrary.load(); workspacesError = nil }
        catch { workspacesError = error.localizedDescription; status = "✗ " + error.localizedDescription }
    }

    func captureWorkspace(name: String, id: UUID = UUID()) -> Workspace {
        Workspace(id: id, name: name, tabs: tabs.map { WorkspaceTab(open: $0.id, route: $0.route, panel: $0.sidePanel?.layout) },
                  selected: selection, layout: showSplit ? split?.layout.rawValue : nil,
                  panes: showSplit ? split?.panes ?? [] : [], fractions: split?.fractions ?? [:])
    }

    /// La restauración requiere un clic y apaga MultiExec. Macros y túneles no se arrancan al abrir un espacio.
    func restoreWorkspace(_ w: Workspace, replacing: Bool) async -> Bool {
        guard let entries = await w.tabsToOpen(replacing: replacing, anyTab: !tabs.isEmpty, sessions: sessions, ask: .alert,
                                               say: { status = $0 }) else { return false }
        multiExecOn = false; automation.abortAll()
        if replacing { for s in tabs { close(s) }; split = nil; showSplit = false }
        var ids: [UUID: UUID] = [:]
        for entry in entries {
            let s = open(entry.route); ids[entry.id] = s.id
            if let layout = entry.panel, SFTPPanel.offers(s.route) {
                s.sidePanel?.close()
                let panel = SFTPSidePanel(key: SFTPPanel.key(for: s.route), layout: layout, model: self)
                s.sidePanel = panel
                if layout.visible { panel.show(in: s) }
            }
        }
        if let raw = w.layout, let layout = Split.Layout(rawValue: raw) {
            let panes = w.panes.compactMap { ids[$0] }
            if !panes.isEmpty { split = Split(layout: layout, panes: panes, fractions: w.fractions); showSplit = true }
        } else if showSplit {
            showSplit = false            // (un espacio sin vista dividida: que se vea la pestaña elegida; la vista sigue)
        }
        selection = w.selected.flatMap { ids[$0] } ?? entries.first.flatMap { ids[$0.id] }
        saveOpenTabs()
        status = L("✓ Espacio «\(w.name)» abierto (\(ids.count) pestañas)")
        return true
    }

    func splitWeights(_ key: String, count: Int) -> [Double] { Workspace.weights(split?.fractions[key], count: count) }
    func setSplitWeights(_ weights: [Double], key: String) {
        guard var sp = split else { return }; sp.fractions[key] = weights; split = sp
    }
}

struct WorkspaceSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    @Stored private var draft = WorkspaceDraft()

    private var host: WorkspaceDraft.Host {
        .init(load: {
            if let e = model.workspacesError { throw WorkspaceError(e) }
            return model.workspaces
        }, store: { try $0.save(); model.workspaces = $0 }, capture: { model.captureWorkspace(name: $0, id: $1) },
        restore: { await model.restoreWorkspace($0, replacing: $1) }, ask: .alert, finish: { dismiss() })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Espacios de trabajo")).font(t.ui(19, .bold)).foregroundStyle(SwiftUI.Color(t.accent))
            Text(L("Guarda las pestañas, su orden, la selección y la distribución. Abrir un espacio requiere tu confirmación; MultiExec queda apagado."))
                .font(t.ui(12)).foregroundStyle(SwiftUI.Color(t.dim))
            List(draft.library.workspaces, selection: Binding(get: { draft.selected }, set: { if $0 != draft.selected { draft.choose($0) } })) { w in
                HStack { Text(w.name); Spacer(); Text(L("\(w.tabs.count) pestañas")).foregroundStyle(.secondary) }.tag(w.id)
            }
            .scrollContentBackground(.hidden)
            .background(RoundedRectangle(cornerRadius: t.neon ? 3 : 6).fill(SwiftUI.Color(t.panel).opacity(0.5)))
            .overlay {
                if draft.library.workspaces.isEmpty {
                    Text(L("Aún no hay espacios: abre las pestañas que quieras, ponle un nombre y pulsa «Guardar disposición actual»."))
                        .font(t.ui(12)).foregroundStyle(SwiftUI.Color(t.dim)).multilineTextAlignment(.center).padding(30)
                }
            }
            HStack {
                TextField(L("Nombre del espacio"), text: $draft.name)
                Button(L("Guardar disposición actual")) { draft.save(host) }.disabled(!draft.canSave(anyTab: !model.tabs.isEmpty))
                Button(L("Nuevo")) { draft.choose(nil) }
            }
            Text(draft.note).font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim)).lineLimit(3)
            HStack {
                Button(L("Borrar…")) { draft.remove(host) }.disabled(!draft.canRemove)
                Spacer()
                Button(L("Añadir pestañas")) { draft.open(host, replacing: false) }.disabled(draft.picked == nil)
                Button(L("Sustituir pestañas")) { draft.open(host, replacing: true) }.disabled(draft.picked == nil)
                Button(L("Cerrar")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20).frame(width: 720, height: 480).background(SwiftUI.Color(t.background))
        .disabled(draft.busy).interactiveDismissDisabled(draft.busy)
        .onAppear { draft.load(host) }
    }
}
