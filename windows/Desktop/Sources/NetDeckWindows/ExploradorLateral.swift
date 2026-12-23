import Foundation
import NetDeckCore
import WinUI

/// El explorador SFTP al lado del terminal ssh (`SFTPSidePanelView` del Mac): el borde que se arrastra y, dentro, la espera a
/// que entre el terminal, por qué no puede haber explorador o el explorador compacto. Cuándo conecta es de `SFTPSidePanel`
/// (núcleo). El ancho y si se ve, por sesión, en `ajustesSFTP`. // no verificado en Windows
@MainActor
final class LateralSFTP {
    let view = Grid()
    private unowned let app: NetDeckWindows
    private var lados: [ObjectIdentifier: Lado] = [:]
    private let zona = Border(), asa = Border(), raya = Border(), brillo = Border(), nota = StackPanel()
    private var botones: [BotonNeon] = []
    private var arrastre: (x: Double, ancho: Double)?
    private var conRaton = false
    private lazy var pintor = Pintor { [weak self] in self?.pintar() }

    private final class Lado {
        let panel: SFTPSidePanel
        var explorador: ExploradorSFTP?
        init(_ panel: SFTPSidePanel) { self.panel = panel }
    }

    init(_ app: NetDeckWindows) {
        self.app = app
        for ancho in [6.0, nil] {
            let c = ColumnDefinition()
            c.width = GridLength(value: ancho ?? 1, gridUnitType: ancho == nil ? .auto : .pixel)
            view.columnDefinitions.append(c)
        }
        raya.width = 1
        raya.horizontalAlignment = .center
        raya.isHitTestVisible = false
        nota.padding = Thickness(left: 16, top: 16, right: 16, bottom: 16)
        nota.spacing = 14
        nota.verticalAlignment = .center
        Grid.setColumn(zona, 1)
        for pieza in [asa as FrameworkElement, brillo, raya, zona] { view.children.append(pieza) }
        view.visibility = .collapsed
        montarAsa()
        aplicarEstilo()
    }

    /// Las que tienen panel, a la vista o no.
    var paneles: [ObjectIdentifier: SFTPPanelLayout] { lados.mapValues(\.panel.layout) }

    func aplicarEstilo() {
        zona.background = EstiloMac.actual.fondo
        asa.background = EstiloMac.actual.barra
        ToolTipService.setToolTip(asa, L("Arrastra para cambiar el ancho del explorador"))
        pintarAsa()
        for lado in lados.values { lado.explorador?.aplicarEstilo() }
        pintor.ya()
    }

    // MARK: - mostrar, ocultar y cerrar

    func mostrar(_ tab: PestanaTerminal, ya: Bool = false) {
        let clave = SFTPPanel.key(for: tab.route), id = ObjectIdentifier(tab)
        let lado = lados[id] ?? Lado(SFTPSidePanel(key: clave, layout: app.ajustesSFTP.layout(for: clave), host: app))
        lados[id] = lado
        lado.panel.show(for: tab.route, now: ya || (tab.loggedIn && !tab.closed))
        asegurar(lado, tab)
        pintor.ya()
    }

    /// Ocultarlo no corta su conexión.
    func alternar(_ tab: PestanaTerminal) {
        if let panel = lados[ObjectIdentifier(tab)]?.panel, panel.visible {
            panel.visible = false
            panel.waitingForLogin = false
            app.focusTerminal()
        } else {
            mostrar(tab)
        }
        recordar(tab)
    }

    /// Ha llegado texto a una pestaña: si acaba de entrar y se estaba esperando, se conecta.
    func haEntrado(_ tab: PestanaTerminal) {
        guard let lado = lados[ObjectIdentifier(tab)], lado.panel.waitingForLogin, tab.loggedIn, !tab.closed else { return }
        lado.panel.terminalLoggedIn(tab.route)
        asegurar(lado, tab)
    }

    func cerrar(_ tab: PestanaTerminal) {
        lados.removeValue(forKey: ObjectIdentifier(tab))?.panel.close()
        pintor.ya()
    }

    func cerrarTodo() { for lado in lados.values { lado.panel.close() } }

    /// Ha cambiado la pestaña a la vista.
    func pintarAhora() { pintor.ya() }

    private func recordar(_ tab: PestanaTerminal) {
        guard let panel = lados[ObjectIdentifier(tab)]?.panel else { return }
        var disposicion = app.ajustesSFTP.layout(for: panel.key)
        disposicion.visible = panel.visible
        do { try app.ajustesSFTP.set(disposicion, for: panel.key) } catch {
            ErrorLog.warning("panel-sftp", "no se ha podido guardar: \(error.localizedDescription)")
        }
    }

    /// La vista del explorador que haya ahora, también en una pestaña que no se ve («Enviar a…» llega a ella).
    private func asegurar(_ lado: Lado, _ tab: PestanaTerminal) {
        guard let browser = lado.panel.browser else {
            lado.explorador = nil
            return
        }
        guard lado.explorador?.browser !== browser else { return }
        let explorador = ExploradorSFTP(browser, app: app, compacto: true)
        explorador.alReintentar = { [weak self, weak lado, weak tab] in
            guard let self, let lado, let tab else { return }
            lado.panel.retry(for: tab.route)
            asegurar(lado, tab)
        }
        explorador.alOcultar = { [weak app, weak tab] in if let app, let tab { app.alternarLateralSFTP(tab) } }
        lado.explorador = explorador
    }

    // MARK: - pintar

    private func pintar() {
        guard !app.panelDividido, let tab = app.selected, let lado = lados[ObjectIdentifier(tab)], lado.panel.visible else {
            zona.child = nil
            view.visibility = .collapsed
            return
        }
        view.visibility = .visible
        zona.width = SFTPPanelLayout.clamp(app.ajustesSFTP.layout(for: lado.panel.key).width, available: app.anchoVentana)
        if let motivo = lado.panel.unavailable {
            avisar(Glifo.aviso, motivo, color: EstiloMac.actual.aviso, conectar: nil, tab)
        } else if let explorador = lado.explorador, explorador.browser.state != .idle {
            if zona.child != explorador.view { zona.child = explorador.view }
        } else {
            avisar(Glifo.espera, lado.panel.waitingForLogin ? L("El explorador se conecta cuando entre el terminal")
                                                             : L("Explorador SFTP sin conectar"),
                   color: EstiloMac.actual.acento2, conectar: { [weak self, weak tab] in if let tab { self?.mostrar(tab, ya: true) } }, tab)
        }
    }

    private func avisar(_ glifo: String, _ texto: String, color: SolidColorBrush, conectar: (() -> Void)?, _ tab: PestanaTerminal) {
        let e = EstiloMac.actual
        let letras = e.parrafo(texto, tamano: 12.5)
        letras.textAlignment = .center
        letras.maxWidth = 320
        botones = [BotonNeon(L("Ocultar"), glifo: Glifo.panelDerecho, tinte: e.tema.accent, estilo: e, id: "SFTP_OcultarEspera") { [weak app, weak tab] in
            if let app, let tab { app.alternarLateralSFTP(tab) }
        }]
        if let conectar {
            let ya = BotonNeon(L("Conectar ya"), glifo: Glifo.conectar, tinte: e.tema.accent, estilo: e, id: "SFTP_ConectarYa", accion: conectar)
            ya.activo = true
            botones.insert(ya, at: 0)
        }
        nota.children.clear()
        for pieza in [EstiloMac.icono(glifo, tamano: 28, color: color), letras, e.enLinea(botones.map(\.vista))] as [FrameworkElement] {
            pieza.horizontalAlignment = .center
            nota.children.append(pieza)
        }
        if zona.child != nota { zona.child = nota }
    }

    // MARK: - el borde

    private func montarAsa() {
        asa.pointerEntered.addHandler { [weak self] _, _ in self?.conRaton = true; self?.pintarAsa() }
        asa.pointerExited.addHandler { [weak self] _, _ in self?.conRaton = false; self?.pintarAsa() }
        asa.pointerPressed.addHandler { [weak self] _, args in
            guard let self, let args, let punto = try? args.getCurrentPoint(nil), punto.properties.isLeftButtonPressed else { return }
            arrastre = (Double(punto.position.x), zona.width)
            _ = try? asa.capturePointer(args.pointer)
            args.handled = true
        }
        asa.pointerMoved.addHandler { [weak self] _, args in
            guard let self, let arrastre, let args, let punto = try? args.getCurrentPoint(nil) else { return }
            zona.width = SFTPPanelLayout.clamp(arrastre.ancho + arrastre.x - Double(punto.position.x), available: app.anchoVentana)
            args.handled = true
        }
        asa.pointerReleased.addHandler { [weak self] _, args in
            guard let self, arrastre != nil, let args else { return }
            arrastre = nil
            try? asa.releasePointerCapture(args.pointer)
            if let tab = app.selected, let panel = lados[ObjectIdentifier(tab)]?.panel {
                panel.width = zona.width
                try? app.ajustesSFTP.set(panel.layout, for: panel.key)
            }
            pintarAsa()
            args.handled = true
        }
        asa.pointerCaptureLost.addHandler { [weak self] _, _ in self?.arrastre = nil; self?.pintarAsa() }
    }

    /// La raya: del panel; en acento al pasar el ratón o al arrastrar.
    private func pintarAsa() {
        let e = EstiloMac.actual, viva = conRaton || arrastre != nil
        raya.background = EstiloMac.pincel(viva ? e.tema.accent : e.tema.panel, alfa: 0.35)
        e.lineaNeon(brillo, color: viva ? e.acento.color : e.panel.color, orilla: .izquierda)
        brillo.margin.left += 3
    }
}
