import Foundation
import NetDeckCore

/// Los espacios de trabajo en la ventana: la disposición de ahora y cómo se abre una guardada (`captureWorkspace` y
/// `restoreWorkspace` del Mac). La hoja es `PanelEspacios`. // no verificado en Windows
extension NetDeckWindows {
    func showWorkspaces() {
        estado = ""
        MainActor.assumeIsolated { espacios.mostrar() }
        showPanel(MainActor.assumeIsolated { espacios.view })
    }

    @MainActor
    var hostEspacios: WorkspaceDraft.Host {
        .init(load: { [self] in isDemo ? espacios.demo : try WorkspaceLibrary.load() },
              store: { [self] lib in
                  if let problema = lib.problem { throw WorkspaceError(problema) }
                  if isDemo { espacios.demo = lib } else { try lib.save() }
              }, capture: { [self] in disposicionActual($0, $1) },
              restore: { [self] in await restaurar($0, sustituyendo: $1) }, ask: .pregunta("Espacios_Pregunta"),
              finish: { [self] in showPanel(nil) })
    }

    private func disposicionActual(_ nombre: String, _ id: Workspace.ID) -> Workspace {
        let paneles = panelDividido ? terminalesVisibles.compactMap { $0?.id } : []
        return Workspace(id: id, name: nombre, tabs: terminals.map { tab in
            let panel = panelesSFTP[ObjectIdentifier(tab)].map { lateral in
                SFTPPanelLayout(visible: lateral.visible, width: ajustesSFTP.layout(for: SFTPPanel.key(for: tab.route)).width)
            }
            return WorkspaceTab(open: tab.id, route: tab.route, panel: panel)
        }, selected: selected?.id, layout: modoDivision?.rawValue, panes: paneles, fractions: panelDividido ? pesosDivision : [:])
    }

    /// Requiere un clic y apaga MultiExec. Macros y túneles no se arrancan al abrir un espacio.
    @MainActor
    private func restaurar(_ w: Workspace, sustituyendo: Bool) async -> Bool {
        guard let entradas = await w.tabsToOpen(replacing: sustituyendo, anyTab: !terminals.isEmpty, sessions: sessions,
                                                ask: .pregunta("Espacios_Pregunta"), say: { estado = $0 }) else { return false }
        multiActivo = false
        automatismos.abortAll()
        refrescarEtiquetas()
        if sustituyendo { for tab in terminals { cerrarPestana(tab) } }
        var abiertas: [WorkspaceTab.ID: PestanaTerminal] = [:]
        for entrada in entradas {
            guard let tab = open(entrada.route) else { continue }        // (el motivo ya está en `estado`)
            abiertas[entrada.id] = tab
            if let panel = entrada.panel, SFTPPanel.offers(tab.route) { restaurarLateral(panel, en: tab) }
        }
        guard let elegida = w.selected.flatMap({ abiertas[$0] }) ?? entradas.lazy.compactMap({ abiertas[$0.id] }).first else { return false }
        let paneles = w.panes.compactMap { abiertas[$0] }
        if let modo = w.layout.flatMap(DisposicionTerminal.init(rawValue:)), !paneles.isEmpty {
            pesosDivision = w.fractions
            if paneles.contains(where: { $0 === elegida }) {
                mostrarDivision(paneles, modo: modo, activa: elegida, forzar: true)
            } else {
                vistaGuardada = (modo, paneles)
                select(elegida)
            }
        } else {
            select(elegida)                 // (un espacio sin vista dividida: la que hubiera sigue en «VISTA»)
        }
        estado = L("✓ Espacio «\(w.name)» abierto (\(abiertas.count) pestañas)")
        return true
    }

    /// Como estaba en el espacio, y no como quedó la última vez con esa sesión (`open` lo ha abierto así).
    private func restaurarLateral(_ panel: SFTPPanelLayout, en tab: PestanaTerminal) {
        guard panel.visible else { return cerrarLateralSFTP(tab) }
        let clave = SFTPPanel.key(for: tab.route)
        var suya = ajustesSFTP.layout(for: clave)
        suya.width = panel.width
        try? ajustesSFTP.set(suya, for: clave)
        if panelesSFTP[ObjectIdentifier(tab)] == nil { prepararLateralSFTP(tab) }
    }
}
