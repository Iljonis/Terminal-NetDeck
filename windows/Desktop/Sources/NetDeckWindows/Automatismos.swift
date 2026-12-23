import Foundation
import NetDeckCore
import Observation
import WinSDK
import WinUI

/// La ventana, vista por `TabAutomation`: el teclado, el pegado, las macros, los botones, las listas y MultiExec son los del
/// Mac (`AppModel`); aquí sólo se pintan y se preguntan. // no verificado en Windows
@MainActor
extension NetDeckWindows: AutomationWindow {
    var openTabs: [any ConnectionHost] { terminals }
    var activeTab: (any ConnectionHost)? { selected }
    var multiExecTabs: [any ConnectionHost] { enMulti }
    var multiExecOn: Bool { multiActivo }
    var status: String {
        get { estado }
        set { estado = newValue }
    }
    var buttons: ButtonFile { archivoBotones }
    var macros: MacroLibrary { isDemo ? macrosDemo : MacroLibrary.load().library }
    var store: CredentialStore { credenciales.store }
    var policy: CredentialPolicy { CredentialPolicy() }
    var ledger: CredentialLedger { ledgerClaves }
    var devicePasswordMode: PasswordAutomation.Mode { isDemo ? .off : settings.modoClaveEquipo }

    func mayHaveCredential(_ name: String) -> Bool { credenciales.mayContain(.named(name)) }
    func isOpen(_ tab: any ConnectionHost) -> Bool { (tab as? PestanaTerminal)?.cerrada == false }

    func confirm(_ title: String, _ message: String, ok: String, dangerous: Bool) async -> Bool {
        await preguntaDelante.confirmar(title, message, ok: ok, destructivo: dangerous, id: "Confirmar")
    }

    /// La de la ventana de delante: una pestaña suelta lleva la suya.
    private var preguntaDelante: Pregunta {
        let delante = GetForegroundWindow()
        return ventanasPestana.values.first { VentanaWin32.suelta(titulo: $0.window.title) == delante }?.pregunta ?? .principal
    }

    func setNotice(_ event: PasswordAutomation.Event?, in tab: any ConnectionHost) {
        (tab as? PestanaTerminal)?.avisoClave = event
        pintarAvisosClave()
    }

    func activate(_ tab: any ConnectionHost) {
        if let tab = tab as? PestanaTerminal, selected !== tab { select(tab) }
    }

    func focus(_ tab: (any ConnectionHost)?) {
        if let tab = tab as? PestanaTerminal, let suelta = ventanasPestana[ObjectIdentifier(tab)] {
            _ = try? suelta.vista.surface.focus(.programmatic)
        } else {
            focusTerminal()
        }
    }

    func openTab(_ route: ConnectionRoute) -> (any ConnectionHost)? { open(route) }

    func connect(to text: String) {
        showPanel(nil)
        conectarRapido(text, salto: "")
    }

    func fill(_ button: CommandButton, only: (any ConnectionHost)?) {
        let tab = only ?? activeTab, copiado = pasteboardText()
        // (la pantalla y algo de lo anterior)
        let pantalla = tab.map { $0.lines(from: max(0, $0.cursorRow - 300)).joined(separator: "\n") } ?? ""
        huecos.show(button, multiExec: multiActivo && only == nil) { nombre in
            ButtonHoles.suggestions(for: nombre, clipboard: copiado, screen: pantalla, remembered: ButtonHoles.remembered(nombre))
        }
        huecos.onEnviar = { [weak self] boton, valores in
            self?.mostrarSubhoja(nil)
            self?.auto { $0.run(boton, values: valores, only: only) }
        }
        mostrarSubhoja(huecos.view)
        if only != nil { try? window?.activate() }              // (pedido desde una ventana suelta)
    }

    func showMacroDraft() { if !modal { showMacros() } }

    func showTogether(_ tabs: [any ConnectionHost], stuck: [any ConnectionHost]) {
        excluidasMulti.formUnion(stuck.compactMap { $0 as? PestanaTerminal }.map(ObjectIdentifier.init))
        let pestanas = tabs.compactMap { $0 as? PestanaTerminal }.filter { t in terminals.contains { $0 === t } }
        if let primera = pestanas.first { mostrarDivision(pestanas, modo: .grid, activa: primera) }
    }
}

/// Lo que hace la ventana con ella, en el hilo de WinUI (que es el principal).
extension NetDeckWindows {
    @discardableResult
    func auto<T: Sendable>(_ accion: @MainActor (TabAutomation) -> T) -> T {
        MainActor.assumeIsolated { accion(automatismos) }
    }

    var todas: [PestanaTerminal] { terminals + ventanasPestana.values.map(\.session) }

    /// Las que reciben lo que se escribe con MultiExec: las que se ven en la vista dividida o, sin ella, todas.
    var enMulti: [PestanaTerminal] {
        (panelDividido ? terminalesVisibles.compactMap { $0 } : terminals).filter {
            $0.route.acceptsMultiExec && !$0.closed && !excluidasMulti.contains(ObjectIdentifier($0))
        }
    }

    /// «Parar»: lo automático de todas las pestañas (`AppCore.abortEverywhere` del Mac).
    func cortarTodo() {
        auto { $0.abortAll() }
        ventanasPestana.values.forEach { $0.session.cancelar() }
    }

    func reproducir(_ macro: Macro, todas: Bool) {
        showPanel(nil)
        Task { @MainActor [weak self] in await self?.automatismos.run(macro, toAll: todas) }
    }

    /// Los iconos siguen a la grabación y a la macro en marcha. Se llama una vez: se vuelve a apuntar sola.
    func vigilarAutomatismos() {
        MainActor.assumeIsolated {
            withObservationTracking {
                _ = (automatismos.recording, automatismos.macroRunning)
            } onChange: { [weak self] in
                self?.onUI {
                    $0.actualizarIconosActivos()
                    $0.vigilarAutomatismos()
                }
            }
        }
    }

    // MARK: - teclado y pegado (`userInput` y `reviewPaste` del Mac)

    /// Una tecla en el terminal de `tab`. Terminada la conexión, Intro la abre otra vez y Esc cierra la pestaña.
    func emitirTecleo(_ texto: String, a tab: PestanaTerminal) {
        // (con una hoja o una pregunta delante no va al equipo: tardan un instante en quitarle el teclado)
        guard !hayEmergente || ventanasPestana[ObjectIdentifier(tab)] != nil, auto({ $0.confirmingEnter }) != tab.id else { return }
        guard !tab.closed else {
            if texto == "\r" { reconectar(tab) } else if texto == "\u{1b}" { cerrarPestana(tab) }
            return
        }
        let meta = tab.perfil.optionAsMeta == true && GetKeyState(Int32(VK_MENU)) < 0
            && GetKeyState(Int32(VK_CONTROL)) >= 0 && texto.unicodeScalars.allSatisfy { $0.value >= 32 }
        let bytes = Array((meta ? "\u{1b}" + texto : texto).utf8)
        if !auto({ $0.typed(bytes, in: tab) }) { tab.teclear(bytes) }
    }

    /// Pegar el portapapeles en la pestaña elegida.
    func safePaste() {
        if let selected, let texto = pasteboardText(), !texto.isEmpty { pegar(texto, en: selected) }
    }

    /// «Pegado seguro…» (barra y Herramientas): el portapapeles, para retocarlo y enviarlo línea a línea.
    func pegadoSeguro() {
        panelPegado.seguro(pasteboardText() ?? "", aTodas: false)
        showPanel(panelPegado.view)
    }

    func pegar(_ texto: String, en tab: PestanaTerminal) {
        guard tab.admitePegar else { return }
        guard let revision = auto({ $0.review(texto, in: tab, enabled: settings.revisarPegado, threshold: settings.umbralPegado) }) else {
            return pegarYa(texto, en: tab)
        }
        if let suelta = ventanasPestana[ObjectIdentifier(tab)] { return preguntarPegado(revision, en: suelta) }
        guard !modal else { estado = L("⎋ Cierra lo que está abierto para revisar y pegar ese texto"); return }
        panelPegado.revisar(revision)
        showPanel(panelPegado.view)
    }

    private func pegarYa(_ texto: String, en tab: PestanaTerminal) {
        let bytes = tab.bytesDePegar(texto)
        if !auto({ $0.typed(bytes, in: tab, pasting: true) }) { tab.teclear(bytes) }
    }

    /// «Pegar» en la revisión. Si mientras tanto ha cambiado a cuántas pestañas va, se enseña otra vez.
    func aceptarPegado(_ revision: PendingPaste) {
        guard let tab = terminals.first(where: { $0.id == revision.tab }), tab.admitePegar else { return showPanel(nil) }
        var p = revision
        guard auto({ $0.accepts(&p, in: tab) }) else { return panelPegado.revisar(p) }
        showPanel(nil)
        pegarYa(p.text, en: tab)
    }

    /// Una ventana suelta no tiene tarjeta: se pregunta encima de su terminal, con las primeras líneas y las peligrosas.
    private func preguntarPegado(_ p: PendingPaste, en suelta: VentanaPestana) {
        let peligrosas = Set(p.review.dangerous)
        let vistas = p.review.rows.indices.filter { $0 < 8 || peligrosas.contains($0) }.prefix(14)
        var lineas = vistas.map { (peligrosas.contains($0) ? "⚠ " : "") + PasteRules.visible(p.review.rows[$0]) }
        if vistas.count < p.review.rows.count { lineas.append("…") }
        Task { @MainActor [weak self] in
            let titulo = p.review.count == 1 ? L("¿Pegar 1 línea?") : L("¿Pegar \(String(p.review.count)) líneas?")
            guard await suelta.pregunta.confirmar(titulo, lineas.joined(separator: "\n"), ok: L("Pegar"),
                                                  destructivo: !peligrosas.isEmpty, id: "PegarSuelta"), suelta.session.admitePegar else { return }
            self?.pegarYa(p.text, en: suelta.session)
        }
    }
}
