import Foundation
import NetDeckCore
import WinUI

/// La pestaña SFTP/FTP con dos paneles, como el Mac (`TwoPaneBrowser`) y FileZilla: a la izquierda las carpetas de este equipo
/// (el mismo explorador sobre `LocalFileSystem`) y a la derecha el servidor; en medio, → sube lo elegido a la izquierda y ←
/// baja lo elegido a la derecha. También se copia arrastrando filas de un panel al otro y con doble clic en un archivo. El
/// panel local se oculta con «Panel local» de la barra del servidor (se recuerda para todas las pestañas). El borde entre los
/// dos se arrastra (`PaneSplit`, del núcleo) y un doble clic lo pone a mitad y mitad. // no verificado en Windows
@MainActor
final class ExploradorDoble {
    let view = Grid()
    let remoto: ExploradorSFTP
    let local: ExploradorSFTP
    nonisolated var punto: TabStatus { remoto.punto }

    private let contenido = Grid()
    private let columnaLocal = ColumnDefinition(), columnaAsa = ColumnDefinition(), columnaFlechas = ColumnDefinition()
    private let columnaRemoto = ColumnDefinition()
    private let flechas = Grid()
    private let fondoFlechas = Border()
    // el borde que se arrastra entre los dos paneles (6 de ancho, con la raya de 2 en medio)
    private let asa = Border()
    private let rayaAsa = Border()
    /// La parte del ancho que se lleva el panel local (`PaneSplit`).
    private var fraccion = PaneSplit.fallback
    private var arrastrando = false
    private var conRaton = false
    private let subir = Button(), bajar = Button()
    private let rayas = [Border(), Border()]
    private var visible: Bool?
    private lazy var pintor = Pintor { [weak self] in self?.pintarFlechas() }

    init(_ route: ConnectionRoute, app: NetDeckWindows) {
        let clave = SFTPPanel.key(for: route)
        let deAqui = RemoteBrowser(localStart: app.ajustesSFTP.localFolder(for: clave), host: app)
        if !app.isDemo {
            deAqui.onNavigate = { [weak app] carpeta in
                do { try app?.ajustesSFTP.setLocalFolder(carpeta, for: clave) } catch {
                    ErrorLog.error("panel-sftp", "no se ha podido guardar la carpeta local: \(error.localizedDescription)")
                }
            }
        }
        remoto = ExploradorSFTP(RemoteBrowser(route: route, host: app), app: app)
        local = ExploradorSFTP(deAqui, app: app)
        columnaAsa.width = GridLength(value: 6, gridUnitType: .pixel)
        columnaFlechas.width = GridLength(value: 1, gridUnitType: .auto)
        for c in [columnaLocal, columnaAsa, columnaFlechas, columnaRemoto] { contenido.columnDefinitions.append(c) }
        for (columna, pieza) in [(0, local.view as FrameworkElement), (1, asa), (2, fondoFlechas), (3, remoto.view)] {
            Grid.setColumn(pieza, Int32(columna))
            contenido.children.append(pieza)
        }
        montarAsa()
        montarFlechas()
        view.children.append(contenido)
        local.alOtro = { [weak self] in self?.copiar($0, subiendo: true) }
        remoto.alternarLocal = { [weak app] in app?.alternarPanelLocal() }
        mostrarLocal(app.ajustesSFTP.local.visible)
        vestir()
    }

    // MARK: - lo que usa la ventana

    /// Los colores del tema y, al pasar a otra ventana, los menús y globos de ayuda de nuevo.
    func aplicarEstilo() {
        remoto.aplicarEstilo()
        local.aplicarEstilo()
        vestir()
    }

    /// Con el panel local a la vista, sus dos columnas y el borde; sin él, el del servidor ocupa todo.
    func mostrarLocal(_ si: Bool) {
        guard si != visible else { return }
        visible = si
        if si {
            aplicarFraccion()
        } else {
            columnaLocal.width = GridLength(value: 0, gridUnitType: .pixel)
            columnaRemoto.width = GridLength(value: 1, gridUnitType: .star)
        }
        columnaAsa.width = GridLength(value: si ? 6 : 0, gridUnitType: .pixel)
        for pieza in [asa as FrameworkElement, fondoFlechas, local.view] { pieza.visibility = si ? .visible : .collapsed }
        remoto.localVisible = si
        remoto.alOtro = si ? { [weak self] in self?.copiar($0, subiendo: false) } : nil
        if si { local.browser.connect() }
    }

    private func vestir() {
        let e = EstiloMac.actual
        fondoFlechas.background = e.barra
        pintarAsa()
        ToolTipService.setToolTip(asa, L("Arrastra para cambiar el ancho de los paneles (doble clic: mitad y mitad)"))
        e.vestirIcono(subir, Glifo.haciaDerecha, ayuda: L("Subir lo elegido al servidor"), id: "Doble_Subir")
        e.vestirIcono(bajar, Glifo.haciaIzquierda, ayuda: L("Bajar lo elegido a este equipo"), id: "Doble_Bajar")
        rayas.forEach { $0.child = e.raya(vertical: true) }
        pintor.ya()
    }

    // MARK: - montaje

    /// El borde arrastrable: pulsar y mover lo lleva (la regla, `PaneSplit`); doble clic, mitad y mitad.
    private func montarAsa() {
        asa.background = EstiloMac.actual.transparente             // (transparente pero con clic)
        rayaAsa.width = 2
        rayaAsa.horizontalAlignment = .center
        asa.child = rayaAsa
        AutomationProperties.setAutomationId(asa, "Doble_Separador")
        asa.pointerEntered.addHandler { [weak self] _, _ in
            self?.conRaton = true
            self?.pintarAsa()
        }
        asa.pointerExited.addHandler { [weak self] _, _ in
            self?.conRaton = false
            self?.pintarAsa()
        }
        asa.pointerPressed.addHandler { [weak self] _, args in
            guard let self, let args, let punto = try? args.getCurrentPoint(contenido),
                  punto.properties.isLeftButtonPressed else { return }
            arrastrando = true
            _ = try? asa.capturePointer(args.pointer)
            pintarAsa()
            args.handled = true
        }
        asa.pointerMoved.addHandler { [weak self] _, args in
            guard let self, arrastrando, let args, let punto = try? args.getCurrentPoint(contenido) else { return }
            let usable = contenido.actualWidth - columnaAsa.width.value - fondoFlechas.actualWidth
            fraccion = PaneSplit.fraction(at: Double(punto.position.x), usable: usable)
            aplicarFraccion()
            args.handled = true
        }
        asa.pointerReleased.addHandler { [weak self] _, args in
            guard let self, arrastrando, let args else { return }
            arrastrando = false
            try? asa.releasePointerCapture(args.pointer)
            pintarAsa()
            args.handled = true
        }
        asa.pointerCaptureLost.addHandler { [weak self] _, _ in
            self?.arrastrando = false
            self?.pintarAsa()
        }
        asa.doubleTapped.addHandler { [weak self] _, args in
            guard let self else { return }
            fraccion = PaneSplit.fallback
            aplicarFraccion()
            args?.handled = true
        }
    }

    /// La raya: del panel; en `acento` al pasar el ratón o al arrastrar.
    private func pintarAsa() {
        let e = EstiloMac.actual
        rayaAsa.background = conRaton || arrastrando ? e.acento : e.panel
    }

    /// Los dos paneles se reparten el ancho por `fraccion` (en estrellas: al cambiar la ventana siguen la proporción).
    private func aplicarFraccion() {
        columnaLocal.width = GridLength(value: fraccion * 1000, gridUnitType: .star)
        columnaRemoto.width = GridLength(value: (1 - fraccion) * 1000, gridUnitType: .star)
    }

    private func montarFlechas() {
        let pila = StackPanel()
        pila.spacing = 10
        pila.verticalAlignment = .center
        pila.children.append(subir)
        pila.children.append(bajar)
        fondoFlechas.child = flechas
        flechas.width = 34
        for (raya, lado) in zip(rayas, [HorizontalAlignment.left, .right]) {
            raya.horizontalAlignment = lado
            flechas.children.append(raya)
        }
        for b in [subir, bajar] { b.horizontalAlignment = .center }
        flechas.children.append(pila)
        subir.click.addHandler { [weak self] _, _ in if let self { copiar(local.browser.selectedEntries, subiendo: true) } }
        bajar.click.addHandler { [weak self] _, _ in if let self { copiar(remoto.browser.selectedEntries, subiendo: false) } }
    }

    private func pintarFlechas() {
        let deAqui = local.browser, servidor = remoto.browser
        let listos = deAqui.state == .connected && servidor.state == .connected
        EstiloMac.activar(subir, listos && !deAqui.selection.isEmpty)
        EstiloMac.activar(bajar, listos && !servidor.selection.isEmpty)
        let carpeta = LocalFileSystem.native(deAqui.path, windows: true).map(AppPaths.tilde) ?? deAqui.label
        ToolTipService.setToolTip(subir, L("Subir lo elegido al servidor (a \(servidor.path))"))
        ToolTipService.setToolTip(bajar, L("Bajar lo elegido a este equipo (a \(carpeta))"))
    }

    /// De un panel al otro, a la carpeta abierta del destino (al arrastrar se ocupa cada panel).
    private func copiar(_ entries: [RemoteEntry], subiendo: Bool) {
        let (de, a) = subiendo ? (local.browser, remoto.browser) : (remoto.browser, local.browser)
        guard de.state == .connected, a.state == .connected else { return }
        de.send(entries, to: a)
    }
}
