import Foundation
import NetDeckCore
import WinSDK
import WinUI

/// El explorador SFTP/FTP (`RemoteBrowserView` del Mac): barra de iconos (`ExploradorBarra.swift`), ruta con migas,
/// cabecera de columnas, filas de 24 y pie. En el área principal, `compacto` al lado del terminal ssh, o de este equipo (el
/// panel izquierdo de `ExploradorDoble`). Conectar, navegar, elegir, preguntar y copiar es de `RemoteBrowser` (núcleo, el
/// mismo que el Mac): aquí sólo se pinta. // no verificado en Windows
@MainActor
final class ExploradorSFTP {
    let view = Grid()
    let browser: RemoteBrowser
    let compacto: Bool
    unowned let app: NetDeckWindows

    /// Explorador de dos paneles: copiar lo elegido al otro panel (doble clic y menú). Con él, el panel va más estrecho: sin
    /// permisos ni propietario, y sin subir ni descargar en la barra (lo hacen las flechas).
    var alOtro: (([RemoteEntry]) -> Void)? { didSet { if (alOtro == nil) != (oldValue == nil) { aplicarEstilo() } } }
    var dosPaneles: Bool { alOtro != nil }
    /// El botón «Panel local» de la barra del servidor (nil: no sale).
    var alternarLocal: (() -> Void)?
    var localVisible = false { didSet { if localVisible != oldValue { aplicarEstilo() } } }
    /// «Vista gráfica / Consola» de la pestaña, en la barra tras «Panel local».
    var selector: SelectorModo? { didSet { ponerSelector() } }
    /// Al lado del terminal: volver a conectar y ocultar el panel.
    var alReintentar: (() -> Void)?
    var alOcultar: (() -> Void)?
    /// Ha cambiado la conexión (el punto de la pestaña SFTP/FTP es el de su explorador).
    var alCambiarEstado: (() -> Void)?

    // Lo que miran otros ficheros de la ventana:
    var local: Bool { browser.isLocal }
    var esFTP: Bool { browser.isFTP }
    /// La conexión, si está lista.
    var sistema: (any RemoteFileSystem)? { browser.state == .connected ? browser.fs : nil }
    nonisolated var punto: TabStatus { MainActor.assumeIsolated { browser.tabStatus } }

    /// Los exploradores que hay (sin retenerlos): a cuáles enviar, cuáles refrescar y de cuál sale un arrastre.
    private struct Debil { weak var valor: ExploradorSFTP? }
    private static var registro: [Debil] = []
    static var abiertos: [ExploradorSFTP] { registro.compactMap(\.valor) }
    /// Lo que se está arrastrando desde una fila (de qué explorador y qué).
    static var arrastre: (origen: ObjectIdentifier, entries: [RemoteEntry])?

    // barra de iconos
    let barra = BarraExplorador()
    // ruta
    private let barraRuta = Border()
    private let migas = StackPanel()
    private let migasVisor = ScrollViewer()
    private let rutaBox = TextBox()
    private let escribirRuta = Button(), copiarRuta = Button()
    private let iconoRuta = TextBlock()
    // lista
    private let cabecera = Border()
    private let zonaLista = Grid()
    private let listaVisor = ScrollViewer()
    private let list = StackPanel()
    private let avisoSoltar = Grid()
    private var filas: [String: PiezasExplorador.Fila] = [:]
    private var pintadas: [DescripcionFila]?
    private var elegidasPintadas: Set<String> = []
    // conectando, contraseña FTP o sin conexión
    private let estadoPanel = StackPanel()
    private var estadoPintado: RemoteBrowser.State?
    private var botonesEstado: [BotonNeon] = []
    private var tarjetaClave: TarjetaClaveFTP?
    // pie
    private let pie = Border()
    private let cuenta = TextBlock(), elegidos = TextBlock(), etiquetaPie = TextBlock()
    private let huecoMensaje = Border()
    private let etiquetaCopias = Button()
    private lazy var filaPie = PiezasExplorador.enFila([(.star, [cuenta, huecoMensaje]), (.star, [elegidos]), (.star, []),
                                                        (.star, [etiquetaCopias]), (.star, [etiquetaPie])])
    private var copiasPintadas: (activas: Int, todas: Int)?
    private var verTransferencias = true
    private let transferencias: PanelTransferencias
    private let md5: PanelMD5
    // los halos de las rayas entre las partes
    private let brilloBarra = Border(), brilloCabecera = Border(), brilloPie = Border()

    /// El ancho del explorador, para quitar columnas antes de aplastar el nombre. Hasta medirlo, el de una ventana normal.
    private(set) var ancho = 900.0
    /// Las columnas con las que están pintadas las filas.
    private var columnasPintadas: PiezasExplorador.Columnas?

    private lazy var pintorBarra = Pintor { [weak self] in self?.pintarBarra() }
    private lazy var pintorCabecera = Pintor { [weak self] in self?.pintarCabecera() }
    private lazy var pintorLista = Pintor { [weak self] in self?.pintarLista() }
    // (cada parte, con lo que mira ella: elegir una fila no rehace la lista ni la ruta)
    private lazy var pintores = [pintorBarra, pintorCabecera, pintorLista, Pintor { [weak self] in self?.pintarEstado() },
                                 Pintor { [weak self] in self?.pintarRuta() }, Pintor { [weak self] in self?.pintarPie() },
                                 Pintor { [weak self] in self?.pintarCopias() }]

    /// Lo que hace que una fila tenga que rehacerse.
    private struct DescripcionFila: Equatable {
        let entry: RemoteEntry
        let nivel: Int
        let abierta, cargando: Bool
    }

    init(_ browser: RemoteBrowser, app: NetDeckWindows, compacto: Bool = false) {
        self.browser = browser
        self.app = app
        self.compacto = compacto
        transferencias = PanelTransferencias(app.transfers)
        md5 = PanelMD5(browser)
        for alto in [GridUnitType.auto, .auto, .auto, .star, .auto, .auto] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            view.rowDefinitions.append(fila)
        }
        montarBarra()
        montarRuta()
        montarLista()
        montarPie()
        estadoPanel.spacing = 14
        estadoPanel.verticalAlignment = .center
        estadoPanel.margin = Thickness(left: 16, top: 24, right: 16, bottom: 24)
        for (fila, elemento) in [(0, barra.view as FrameworkElement), (1, barraRuta), (2, cabecera), (3, zonaLista), (3, estadoPanel),
                                 (4, pie), (5, transferencias.view), (0, brilloBarra), (2, brilloCabecera), (4, brilloPie)] {
            Grid.setRow(elemento, Int32(fila))
            view.children.append(elemento)
        }
        Grid.setRowSpan(md5.view, 6)                        // (la tarjeta del MD5, encima de todo)
        view.children.append(md5.view)
        view.sizeChanged.addHandler { [weak self] _, _ in
            guard let self, view.actualWidth > 0, view.actualWidth != ancho else { return }
            ancho = view.actualWidth
            ajustarBarra()
            guard columnas != columnasPintadas else { return }
            pintorCabecera.ya()
            pintorLista.ya()
        }
        aplicarEstilo()
        Self.registro = Self.registro.filter { $0.valor != nil } + [Debil(valor: self)]
    }

    /// Los colores del tema elegido y los menús y globos de ayuda, de nuevo: al crearlo, al cambiar de tema y al pasar a otra
    /// ventana (WinUI los ata a la primera en que se abren).
    func aplicarEstilo() {
        let e = EstiloMac.actual
        view.background = e.fondo
        vestirBarra(e)
        for (borde, banda, orilla) in [(barra.view, brilloBarra, EstiloMac.Orilla.abajo), (pie, brilloPie, .arriba)] {
            e.separador(borde, banda: banda, orilla: orilla)
        }
        cabecera.borderBrush = EstiloMac.pincel(e.tema.accent2, alfa: 0.35)
        e.lineaNeon(brilloCabecera, color: e.acento2.color, orilla: .abajo)
        barraRuta.background = e.panel(alfa: 0.35)
        cabecera.background = EstiloMac.pincel(e.tema.bar, alfa: 0.8)
        pie.background = e.barra
        for (t, color) in [(cuenta, e.apagado), (elegidos, e.acento), (etiquetaPie, e.apagado)] {
            t.fontFamily = EstiloMac.fuenteInterfaz
            t.foreground = color
        }
        listaVisor.background = e.transparente              // (transparente pero se le puede soltar y pulsar en el hueco)
        listaVisor.contextFlyout = MenuTema.alAbrir { [weak self] in self?.opcionesCarpeta() ?? [] }
        e.vestirIcono(escribirRuta, Glifo.cursorTexto, ayuda: L("Escribir la ruta"), id: "SFTP_EscribirRuta")
        e.vestirIcono(copiarRuta, Glifo.copiar, ayuda: L("Copiar la ruta"), id: "SFTP_CopiarRuta")
        e.vestirCampo(rutaBox, fondo: e.transparente, borde: 0)
        transferencias.aplicarEstilo()
        md5.aplicarEstilo()
        pintadas = nil
        estadoPintado = nil
        copiasPintadas = nil
        for pintor in pintores { pintor.ya() }
    }

    // MARK: - montaje

    private func montarRuta() {
        iconoRuta.fontFamily = EstiloMac.fuenteIconos
        iconoRuta.fontSize = 10
        iconoRuta.verticalAlignment = .center
        iconoRuta.margin = Thickness(left: 0, top: 0, right: 6, bottom: 0)
        migas.orientation = .horizontal
        migas.spacing = 1
        migas.verticalAlignment = .center
        migasVisor.content = migas
        migasVisor.horizontalScrollBarVisibility = .hidden
        migasVisor.horizontalScrollMode = .enabled
        migasVisor.verticalScrollBarVisibility = .disabled
        rutaBox.fontFamily = EstiloMac.fuenteMono
        rutaBox.fontSize = 12
        rutaBox.minHeight = 24
        rutaBox.padding = Thickness(left: 5, top: 3, right: 5, bottom: 3)
        rutaBox.verticalAlignment = .center
        rutaBox.visibility = .collapsed
        AutomationProperties.setAutomationId(rutaBox, "SFTP_Ruta")
        AutomationProperties.setName(rutaBox, L("Escribir la ruta"))
        rutaBox.keyDown.addHandler { [weak self] _, args in
            guard let self, let args, args.key == .enter || args.key == .escape else { return }
            args.handled = true
            let destino = rutaBox.text.trimmingCharacters(in: .whitespaces)
            escribirLaRuta(false)
            if args.key == .enter, let destino = browser.typedPath(destino) { browser.open(destino) }
        }
        escribirRuta.click.addHandler { [weak self] _, _ in self?.escribirLaRuta(true) }
        copiarRuta.click.addHandler { [weak self] _, _ in
            if let self { _ = VistaTerminal.escribirPortapapeles(browser.systemPath(browser.path)) }
        }
        for b in [escribirRuta, copiarRuta] { b.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0) }
        barraRuta.child = PiezasExplorador.enFila([(.auto, [iconoRuta]), (.star, [migasVisor, rutaBox]),
                                                   (.auto, [escribirRuta]), (.auto, [copiarRuta])])
        barraRuta.height = 32
        barraRuta.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
    }

    private func montarLista() {
        cabecera.height = 24
        cabecera.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        cabecera.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 1)
        listaVisor.content = list
        listaVisor.verticalScrollBarVisibility = .auto
        listaVisor.horizontalScrollBarVisibility = .disabled
        list.verticalAlignment = .top
        // (un clic en el hueco: nada elegido; las filas se quedan el suyo)
        listaVisor.tapped.addHandler { [weak self] _, _ in self?.browser.selection = [] }
        // (soltar en el fondo de la lista: a la carpeta abierta, también desde el Explorador de Windows)
        aceptarSueltas(en: listaVisor, carpeta: { [weak self] in self?.browser.path ?? "/" }, externos: true) { [weak self] in
            self?.avisarSuelta($0)
        }
        avisoSoltar.isHitTestVisible = false
        avisoSoltar.visibility = .collapsed
        zonaLista.children.append(listaVisor)
        zonaLista.children.append(avisoSoltar)
    }

    private func montarPie() {
        pie.height = 24
        pie.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        pie.borderThickness = Thickness(left: 0, top: 1, right: 0, bottom: 0)
        for t in [cuenta, elegidos, etiquetaPie] {
            t.fontSize = 10.5
            t.fontWeight.weight = 500
            t.verticalAlignment = .center
            t.textTrimming = .characterEllipsis
        }
        // (12 entre cada dos, por el lado del hueco del centro)
        for pieza in [cuenta, huecoMensaje, elegidos] as [FrameworkElement] { pieza.margin = Thickness(left: 0, top: 0, right: 12, bottom: 0) }
        for pieza in [etiquetaCopias, etiquetaPie] as [FrameworkElement] { pieza.margin = Thickness(left: 12, top: 0, right: 0, bottom: 0) }
        for (t, id) in [(cuenta, "SFTP_Estado"), (elegidos, "SFTP_Elegidos"), (etiquetaPie, "SFTP_Conexion")] {
            AutomationProperties.setAutomationId(t, id)
        }
        huecoMensaje.background = EstiloMac.actual.transparente
        huecoMensaje.tapped.addHandler { [weak self] _, _ in self?.browser.message = nil }
        // («⇅ TRANSFERENCIAS activas/todas»: enseña u oculta la lista de copias)
        etiquetaCopias.minHeight = 0
        etiquetaCopias.minWidth = 0
        etiquetaCopias.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        etiquetaCopias.verticalAlignment = .center
        AutomationProperties.setAutomationId(etiquetaCopias, "SFTP_EtiquetaTransferencias")
        etiquetaCopias.click.addHandler { [weak self] _, _ in
            self?.verTransferencias.toggle()
            self?.pintarCopias()
        }
        PiezasExplorador.repartir(filaPie, [:], hueco: 2)
        pie.child = filaPie
    }

    // MARK: - la ruta

    /// «Escribir la ruta»: el campo en lugar de las migas (Intro va, Esc lo deja como estaba).
    private func escribirLaRuta(_ si: Bool) {
        if si { rutaBox.text = browser.systemPath(browser.path) }
        rutaBox.visibility = si ? .visible : .collapsed
        for pieza in [migasVisor as FrameworkElement, escribirRuta, copiarRuta] { pieza.visibility = si ? .collapsed : .visible }
        if si { _ = try? rutaBox.focus(.programmatic) }
    }

    private func pintarRuta() {
        let e = EstiloMac.actual
        iconoRuta.text = local ? Glifo.equipo : esFTP ? Glifo.disco : Glifo.candado
        iconoRuta.foreground = local ? e.acento2 : esFTP ? e.aviso : e.bien
        ToolTipService.setToolTip(iconoRuta, local ? browser.label : esFTP ? L("FTP: sin cifrar") : L("SFTP: cifrado (ssh)"))
        migas.children.clear()
        let piezas = PiezasExplorador.migas(browser.path, alElegir: { [weak self] in self?.browser.open($0) },
                                            preparar: { [weak self] boton, carpeta in
                                                self?.aceptarSueltas(en: boton, carpeta: { carpeta })
                                            })
        for miga in piezas { migas.children.append(miga) }
    }

    // MARK: - la lista

    private var columnas: PiezasExplorador.Columnas {
        PiezasExplorador.Columnas(visibles: .fit(width: ancho, compact: compacto, twoPane: dosPaneles), compacto: compacto)
    }

    private func pintarCabecera() {
        cabecera.child = PiezasExplorador.cabecera(browser.sortKey, ascendente: browser.ascending, columnas) { [weak self] in
            self?.browser.sort(by: $0)
        }
    }

    private func pintarLista() {
        let elegidas = browser.selection
        let quiero = browser.rows.map {
            DescripcionFila(entry: $0.entry, nivel: $0.depth, abierta: browser.expanded.contains($0.entry.path),
                            cargando: browser.loading.contains($0.entry.path))
        }
        let vacio = browser.filter
        if quiero != pintadas || columnas != columnasPintadas || quiero.isEmpty {
            (pintadas, columnasPintadas) = (quiero, columnas)
            list.children.clear()
            filas = [:]
            for (i, fila) in quiero.enumerated() { list.children.append(vista(de: fila, impar: i % 2 == 1)) }
            if quiero.isEmpty { list.children.append(PiezasExplorador.vacio(filtro: vacio)) }
            elegidasPintadas = elegidas
            for path in filas.keys { pintarFila(path) }
        } else {
            let cambian = elegidasPintadas.symmetricDifference(elegidas)
            elegidasPintadas = elegidas
            for path in cambian { pintarFila(path) }
        }
    }

    private func vista(de fila: DescripcionFila, impar: Bool) -> FrameworkElement {
        let entry = fila.entry
        let plegable = entry.isDirectory
            ? PiezasExplorador.Plegable(abierta: fila.abierta, cargando: fila.cargando, alternar: { [weak self] in self?.browser.toggle(entry) })
            : nil
        let hecha = PiezasExplorador.fila(entry, ruta: browser.shown(entry.path), columnas, nivel: fila.nivel, plegable: plegable, impar: impar)
        let border = hecha.borde
        border.contextFlyout = MenuTema.alAbrir { [weak self] in self?.opcionesFila(entry) ?? [] }
        border.tapped.addHandler { [weak self] _, args in
            args?.handled = true
            self?.elegir(entry)
        }
        border.doubleTapped.addHandler { [weak self] _, args in
            args?.handled = true
            self?.abrir(entry)
        }
        // (se coge la fila o lo elegido; sobre una carpeta se suelta dentro, y sobre un archivo, en su carpeta)
        arrastrable(border, entry)
        let destino = entry.isDirectory ? entry.path : RemotePath.parent(entry.path)
        aceptarSueltas(en: border, carpeta: { destino }) { [weak self, weak hecha] texto in    // (la guarda `filas`)
            self?.avisarSuelta(nil)                          // (el aviso de la lista entera, fuera)
            hecha?.marco?.visibility = texto == nil ? .collapsed : .visible
        }
        border.pointerEntered.addHandler { [weak self] _, _ in self?.pintarFila(entry.path, encima: true) }
        border.pointerExited.addHandler { [weak self] _, _ in self?.pintarFila(entry.path) }
        filas[entry.path] = hecha
        return border
    }

    private func pintarFila(_ path: String, encima: Bool = false) {
        if let fila = filas[path] { PiezasExplorador.pintar(fila, elegida: elegidasPintadas.contains(path), encima: encima) }
    }

    /// Clic: elige; Ctrl suma o quita; Mayús, desde la última pulsada.
    private func elegir(_ entry: RemoteEntry) {
        var s = RemoteSelection(browser.selection, anchor: browser.anchor)
        s.click(entry.path, rows: browser.rows.map(\.entry.path), adding: GetKeyState(Int32(VK_CONTROL)) < 0,
                extending: GetKeyState(Int32(VK_SHIFT)) < 0)
        (browser.selection, browser.anchor) = (s.paths, s.anchor)
    }

    /// Doble clic: en una carpeta, entrar; en un archivo, al otro panel (con los dos) o a Descargas.
    private func abrir(_ entry: RemoteEntry) {
        if entry.isDirectory { browser.open(entry.path) } else if let alOtro { alOtro([entry]) } else if !local {
            descargar([entry], preguntar: false)
        }
    }

    /// Sobre qué actúa el menú de una fila: lo elegido si la fila está entre ello; si no, sólo esa.
    func objetivos(_ entry: RemoteEntry) -> [RemoteEntry] {
        browser.selection.contains(entry.path) ? browser.selectedEntries : [entry]
    }

    /// El borde de rayas y qué pasaría al soltar en la lista (nil: nada encima).
    private func avisarSuelta(_ texto: String?) {
        avisoSoltar.visibility = texto == nil ? .collapsed : .visible
        guard let texto else { return }
        let e = EstiloMac.actual
        let marco = Rectangle(), rayas = DoubleCollection()
        for largo in [3.0, 2] { rayas.append(largo) }         // (6 y 4 px: WinUI los cuenta en gruesos de la raya)
        marco.stroke = e.acento
        marco.strokeThickness = 2
        marco.strokeDashArray = rayas
        marco.radiusX = e.esquinas()
        marco.radiusY = e.esquinas()
        marco.margin = Thickness(left: 6, top: 6, right: 6, bottom: 6)
        let letra = EstiloMac.letra(texto, tamano: 13, peso: 700, color: e.acento)
        letra.horizontalAlignment = .center
        avisoSoltar.children.clear()
        avisoSoltar.children.append(marco)
        avisoSoltar.children.append(letra)
    }

    // MARK: - conectando, la contraseña de FTP o sin conexión

    private func pintarEstado() {
        let estado = browser.state
        let conectado = estado == .connected
        for pieza in [barraRuta as FrameworkElement, cabecera, brilloCabecera, zonaLista] { pieza.visibility = conectado ? .visible : .collapsed }
        estadoPanel.visibility = conectado ? .collapsed : .visible
        guard estado != estadoPintado else { return }          // (lo que se esté escribiendo en la tarjeta de FTP sigue ahí)
        estadoPintado = estado
        Task { [weak self] in self?.alCambiarEstado?() }       // (aparte: lo que mire la ventana no es de este pintor)
        estadoPanel.children.clear()
        tarjetaClave = nil
        botonesEstado = []
        var piezas: [FrameworkElement] = []
        switch estado {
        case .connected: return
        case .connecting, .idle:
            piezas = PiezasExplorador.conectando(browser.label)
            if estado == .connecting {
                botonesEstado = [boton(L("Cancelar"), Glifo.cerrar, tinte: \.bad, id: "SFTP_CancelarConexion") { $0.browser.cancelConnect() }]
            }
        case .needsPassword(let motivo):
            let tarjeta = TarjetaClaveFTP(browser, motivo: motivo, guardable: !app.isDemo)
            tarjetaClave = tarjeta
            piezas = [tarjeta.view]
        case .failed(let motivo):
            piezas = PiezasExplorador.fallo(motivo)
            let reintentar = boton(L("Reintentar"), Glifo.recargar, id: "SFTP_Reintentar") { $0.reconectar() }
            reintentar.activo = true
            botonesEstado = [reintentar]
            if compacto {
                botonesEstado.append(boton(L("Ocultar"), Glifo.panelDerecho, id: "SFTP_OcultarFallo") { $0.alOcultar?() })
            } else if browser.route.transport == .sftp {
                botonesEstado.append(boton(L("Abrir la consola"), Glifo.terminal, tinte: \.accent2, id: "SFTP_AbrirConsola") {
                    $0.selector?.alElegir(true)
                })
            }
        }
        for pieza in piezas {
            pieza.horizontalAlignment = .center
            estadoPanel.children.append(pieza)
        }
        if !botonesEstado.isEmpty {
            let fila = PiezasExplorador.botones(botonesEstado)
            // (de lado a lado, como en el Mac: los 16 del panel son para los textos y 4 son de cada botón)
            fila.margin = Thickness(left: -20, top: 0, right: -20, bottom: 0)
            estadoPanel.children.append(fila)
        }
        tarjetaClave?.enfocar()
    }

    private func boton(_ titulo: String, _ glifo: String, tinte: KeyPath<Theme, RGB> = \.accent, id: String,
                       _ accion: @escaping (ExploradorSFTP) -> Void) -> BotonNeon {
        let e = EstiloMac.actual
        return BotonNeon(titulo, glifo: glifo, tinte: e.tema[keyPath: tinte], estilo: e, id: id) { [weak self] in if let self { accion(self) } }
    }

    func reconectar() { if let alReintentar { alReintentar() } else { browser.reconnect() } }

    // MARK: - el pie

    /// Lo último que ha fallado (un clic lo quita) o «N elementos · tamaño» y «N elegidos»; a la derecha, las copias y la
    /// conexión.
    private func pintarPie() {
        let e = EstiloMac.actual, contar = browser.message == nil && browser.state == .connected
        cuenta.text = contar ? RemoteBrowser.countText(browser.rows.map(\.entry)) : ""
        elegidos.text = contar && !browser.selection.isEmpty ? RemoteBrowser.selectedText(browser.selection.count) : ""
        etiquetaPie.text = compacto ? "" : browser.label
        huecoMensaje.child = nil
        huecoMensaje.visibility = browser.message == nil ? .collapsed : .visible
        if let mensaje = browser.message {
            let t = EstiloMac.letra(mensaje, tamano: 10.5, peso: 500, color: e.mal)
            AutomationProperties.setAutomationId(t, "SFTP_Mensaje")
            huecoMensaje.child = e.recortado(t, porElCentro: true)
        }
        let tope = { (texto: String) in texto.isEmpty ? 0 : EstiloMac.ancho(de: texto, tamano: 10.5, peso: 500) + 12 }
        PiezasExplorador.repartir(filaPie, [0: tope(browser.message ?? cuenta.text), 1: tope(elegidos.text), 4: tope(etiquetaPie.text)])
    }

    /// Han entrado, acabado o salido copias. (Con dos paneles, sólo en el del servidor.)
    private func pintarCopias() {
        let copias = app.transfers, todas = copias.jobs.count, activas = copias.active
        let hay = todas > 0 && !local
        etiquetaCopias.visibility = hay ? .visible : .collapsed
        transferencias.view.visibility = hay && verTransferencias ? .visible : .collapsed
        guard copiasPintadas.map({ $0 != (activas, todas) }) ?? true else { return }   // (cada trozo copiado pasa por aquí)
        copiasPintadas = (activas, todas)
        let e = EstiloMac.actual
        let texto = L("⇅ TRANSFERENCIAS \(activas)/\(todas)"), etiqueta = e.etiqueta(texto, activas > 0 ? e.tema.warning : e.tema.accent2)
        PiezasExplorador.repartir(filaPie, [3: hay ? EstiloMac.ancho(etiqueta) + 12 : 0])
        e.plano(etiquetaCopias)
        etiquetaCopias.content = etiqueta
        EstiloMac.conservarColores(etiquetaCopias, encima: e.acento(alfa: 0.12), pulsado: e.acento(alfa: 0.2))
        AutomationProperties.setName(etiquetaCopias, texto)
    }

    // MARK: - descargar, subir y ver en el Explorador

    /// Archivos y carpetas enteras, sin pisar nada. `preguntar`: se elige la carpeta, empezando en Descargas.
    func descargar(_ lista: [RemoteEntry], preguntar: Bool = true) {
        guard let fs = browser.fs, !lista.isEmpty else { return }
        var carpeta = ArchivosExplorador.downloads
        if preguntar {
            guard let owner = GetActiveWindow() else { return }
            let que = lista.count == 1 ? "«\(lista[0].name)»" : L("\(lista.count) elementos")
            guard let elegida = SelectorArchivos.carpeta(titulo: L("¿Dónde guardo \(que)?"), owner: owner, inicial: carpeta),
                  browser.fs === fs else { return }        // (con el selector abierto, la conexión ha podido cambiar)
            carpeta = elegida
        }
        do {
            try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
            browser.download(lista, to: carpeta)
        } catch { browser.message = "✗ \(error.localizedDescription)" }
    }

    /// (el selector de Windows sólo elige archivos: las carpetas se suben arrastrándolas)
    func subir() {
        guard let owner = GetActiveWindow() else { return }
        do {
            let urls = try SelectorArchivos.abrirVarios(titulo: L("Se suben a \(browser.path)"), tipo: L("Todos los archivos"),
                                                        patron: "*.*", owner: owner)
            if !urls.isEmpty { browser.upload(urls) }
        } catch {
            ErrorLog.error("explorador", "selector de archivos: \(error.localizedDescription)")
            browser.message = "✗ \(error.localizedDescription)"
        }
    }

    /// El panel local: lo elegido (o la carpeta abierta) en el Explorador de Windows.
    func mostrarEnExplorador(_ lista: [RemoteEntry]) {
        if let ruta = lista.first.flatMap({ LocalFileSystem.native($0.path, windows: true) }) {
            ArchivosExplorador.mostrarEnExplorador(URL(fileURLWithPath: ruta))
        } else if let ruta = LocalFileSystem.native(browser.path, windows: true) {
            ArchivosExplorador.abrirEnExplorador("\"\(ruta)\"")
        }
    }
}
