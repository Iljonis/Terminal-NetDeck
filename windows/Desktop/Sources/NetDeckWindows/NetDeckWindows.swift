import Foundation
import NetDeckCore
import struct UWP.Color
import class UWP.UISettings
import struct UWP.FontWeight
import struct UWP.RectInt32
import struct WindowsFoundation.Point
import struct WindowsFoundation.Size
import WinSDK
import WinUI

final class NetDeckWindows: SwiftApplication {
    var window: Window?
    private let tabs = StackPanel()
    private let terminalGrid = Grid()
    private let portada = Portada()
    var vistas: [VistaTerminal] = []
    private var marcosTerminal: [Border] = []
    private var avisosClave: [AvisoClave] = []
    private var cabecerasTerminal: [Grid] = []
    private var filasTerminal: [Grid] = []
    private var separadoresTerminal: [Border] = []
    var pesosDivision: [String: [Double]] = [:]
    var terminalesVisibles: [PestanaTerminal?] = [nil]
    private var disposicionMostrada: DisposicionTerminal?
    private var panelesMostrados = 0
    var vistaGuardada: (modo: DisposicionTerminal, paneles: [PestanaTerminal])?
    var panelActivo = 0
    var modoDivision: DisposicionTerminal?
    lazy var espacios = MainActor.assumeIsolated { PanelEspacios(self) }
    var panelDividido: Bool { modoDivision != nil }
    /// El aviso pasajero de abajo a la derecha (`StatusToast` del Mac): sólo lo importante de `estado`.
    private let avisoBorde = Border()
    private let avisoTexto = TextBlock()
    private var avisoGeneracion = 0
    private var ultimoEstado = ""
    /// «● REC» de la pestaña elegida, en la barra de estado (no encima del texto del terminal).
    private let marcaEstado = MarcaRegistro()
    /// Las contraseñas con las que se acaba de entrar tecleándolas, para ofrecer guardarlas (`typedOffers` del Mac).
    private var tecleadas: [ObjectIdentifier: TypedOffer] = [:] { didSet { pintarAvisosClave() } }
    lazy var ledgerClaves = CredentialLedger.shared()
    /// Las contraseñas guardadas y las que no se escriben solas ahora: lo mismo que ven Ajustes, el menú 🔑 y los selectores.
    private(set) lazy var credenciales = MainActor.assumeIsolated { centroDeCredenciales() }
    var terminals: [PestanaTerminal] = []
    private var arrastrePestana: (sesion: PestanaTerminal, x: Double, y: Double, activo: Bool)?
    private var botonIzquierdoAbajo = false
    /// Se ha pulsado Alt y, de momento, nada más: al soltarla se abre la barra de menús.
    private var altSolo = false
    struct VentanaPestana {
        let window: Window
        let vista: VistaTerminal
        let session: PestanaTerminal
        let titulo: TextBlock
        let contenido = Grid(), barra = Grid(), volver = Button()
        let huecos = HuecosExplorador()
        /// Lo suyo se pregunta y se avisa en ella, no en la principal.
        let pregunta = Pregunta(), aviso = AvisoClave()
    }
    private(set) var ventanasPestana: [ObjectIdentifier: VentanaPestana] = [:]
    weak var selected: PestanaTerminal?
    lazy var sessions = MainActor.assumeIsolated { SessionManager() }
    private let sidebar = StackPanel()
    // Los editores del Mac: cada uno, como hoja y como sección de Ajustes (el de botones, sólo en Ajustes).
    private lazy var gestor = MainActor.assumeIsolated { GestorSesiones(self) }
    private(set) lazy var gestorAjustes = MainActor.assumeIsolated { GestorSesiones(self, embebido: true) }
    private lazy var listas = MainActor.assumeIsolated { HojaListas(self) }
    private(set) lazy var listasAjustes = MainActor.assumeIsolated { HojaListas(self, embebido: true) }
    private(set) lazy var editorBotones = MainActor.assumeIsolated { EditorBotones(self) }
    private var listasDemo = ListLibrary()
    private(set) lazy var ajustes = MainActor.assumeIsolated { PanelAjustes(self) }
    private let selectorColor = PanelSelectorColor()
    /// El editor de una regla del resaltado (Ajustes → Resaltado → «Nueva regla…» o ✎).
    lazy var editorRegla = MainActor.assumeIsolated { EditorRegla(self) }
    var resaltadoDemo: String?
    var highlightConfig: HighlightConfig?
    /// Las de serie, leídas una vez (nil si no se pueden leer).
    lazy var reglasDeSerie: [HighlightRule]? =
        archivosResaltado.app.flatMap { try? HighlightConfig(contentsOf: $0) }?.rules
    private var screenLook: ScreenLook?
    var contrasteActivo = false
    private(set) var temaGlobal: Theme?
    private let paletaBase = PaletaTerminal(tema: Theme.builtIn)
    let panelPegado = PanelPegado()
    /// El teclado, el pegado, las macros, los botones, las listas y MultiExec: lo del Mac, en `Automatismos.swift`.
    private(set) lazy var automatismos = MainActor.assumeIsolated { TabAutomation(self) }
    var multiActivo = false
    /// Las pestañas que reciben lo que se escribe con MultiExec.
    var destinosMulti = 0
    var excluidasMulti: Set<ObjectIdentifier> = []
    /// Dónde va el explorador de las pestañas SFTP/FTP en cada panel (como el Mac: dentro de la ventana, no en la tarjeta).
    let huecosExplorador = HuecosExplorador()
    /// El explorador SFTP al lado del terminal ssh.
    private(set) lazy var lateralSFTP = MainActor.assumeIsolated { LateralSFTP(self) }
    lazy var ajustesSFTP = SFTPPanelStore()
    /// Los huecos {{…}} de un botón, antes de enviarlo (la hoja «Rellenar» del Mac).
    let huecos = PanelHuecos()
    var archivoBotones = ButtonFile()
    private(set) lazy var hojaCredencial = MainActor.assumeIsolated { HojaCredencial(self) }
    private(set) lazy var hojaCambioClave = MainActor.assumeIsolated { HojaCambioClave(self) }
    private let hojaConexion = HojaConexion()
    lazy var buscarRegistros = MainActor.assumeIsolated { PanelBuscarRegistros(self) }
    var favoritas: Set<String> = []
    var ordenFavoritas: [String] { (try? SessionLists.loadFavorites(favoritasURL)) ?? [] }
    private var recientes: [String] = []
    private var favoritasURL: URL { AppPaths.netdeck.appendingPathComponent("favoritas") }
    private var recientesURL: URL { AppPaths.netdeck.appendingPathComponent("recientes") }
    private var plegadosDemo: Set<String> = []
    private var plegados: Set<String> {
        get { isDemo ? plegadosDemo : Set(AppDefaults.shared.stringArray(forKey: "ndGruposPlegados") ?? []) }
        set {
            if isDemo { plegadosDemo = newValue }
            else { AppDefaults.shared.set(Array(newValue), forKey: "ndGruposPlegados") }
        }
    }
    private let panelMacros = PanelMacros()
    var pararGrabacion: Button?
    var macrosDemo = MacroLibrary()
    private let tuneles = PanelTuneles()
    private(set) lazy var asistente = MainActor.assumeIsolated { AsistenteInicio(self) }
    /// La versión nueva que se ha encontrado (`availableUpdate` del Mac): «⬆ Versión … disponible» en la barra de estado.
    private var versionNueva: UpdateInfo?
    var tunnelManager: TunnelManager!
    var settings = ProcessInfo.processInfo.environment["NETDECK_DESKTOP_DEMO"] == "1"
        ? AjustesTerminal.demo() : AjustesTerminal.cargar()
    private var rootView: Grid?
    var anchoVentana: Double? { rootView?.actualWidth }
    /// Ancho medido de la fuente monoespaciada para las columnas de ConPTY.
    /// Colores del tema elegido para el terminal (nil: los del sistema, texto liso).
    private var paleta: PaletaTerminal?
    private var pinceles: [RGB: SolidColorBrush] = [:]
    /// Sesiones editables en memoria: en modo demo es la unica copia (no se escribe a disco).
    var library = SessionFile()
    let isDemo = ProcessInfo.processInfo.environment["NETDECK_DESKTOP_DEMO"] == "1"

    // Marco como el del Mac (EstiloMac): los colores salen del tema del terminal.
    var estilo = EstiloMac(tema: nil)
    private let marco = Grid()
    let bordeSuperior = Border()
    let barraSuperior = Grid()
    let barraMenus = BarraMenus()
    private let tabsScroll = ScrollViewer()
    private var iconosConOcultosAplicados = ToolbarLayout()
    let iconos = StackPanel()
    private let barraBotonesFondo = Border()
    private let barraBotonesGrid = Grid()
    var grupoBotones: String?
    private let colLateral = ColumnDefinition()
    private let ladoBorde = Border()
    private let buscarSesion = CampoBuscar(L("Buscar sesión, equipo, IP, usuario o tipo"), id: "Sidebar_Buscar")
    private let pieBorde = Border()
    private let pieLateral = Grid()
    private let origenSesiones = TextBlock()
    private var sesionLateral: String?
    /// Las filas de sesión de la barra lateral: su botón, la barra de 2 px que marca la elegida y el punto de «abierta».
    private var botonesSesion: [(String, Button, Grid, TextBlock)] = []
    private static let clavesSeccionesLaterales = ["\t★", "\t↻"]
    private let barraEstadoBorde = Border()
    private let temaEtiqueta = TextBlock()
    private let reloj = TextBlock()
    /// Las etiquetas de la barra de estado del Mac (`StatusBar`): ⬆ versión, MULTIEXEC ×n y el modo de las contraseñas.
    private let etiquetas = StackPanel()
    /// Los iconos de la barra a la vista, cada uno con su botón y su halo.
    var iconosBarra: [ToolbarButton: (boton: Button, icono: IconoBarra, halo: Halo)] = [:]
    /// El halo de la línea de la barra de estado (`NeonLine` del Mac), los de las pestañas (que siguen vivos para
    /// rehacer el chaflán al cambiar de tamaño) y los de los paneles de la vista dividida.
    private let haloEstado = Border()
    /// Los de los separadores (`NeonLine(color: t.panel)` del Mac): barra lateral, su pie y la barra de botones.
    private let haloLado = Border()
    private let haloPie = Border()
    private let haloBotones = Border()
    private var halosPestanas: [Halo] = []
    /// La última pestaña hasta la que se deslizó la tira (para no pisar la rueda del ratón en cada repintado).
    private var pestanaALaVista: ObjectIdentifier?
    /// Cómo repintar el punto, el «•» y la ayuda de cada pestaña de la tira sin rehacerla.
    private var pintoresPestana: [ObjectIdentifier: () -> Void] = [:]
    private var botonesPestana: [Button] = []
    private var anchoPestana = 200.0
    /// Lo mismo en la cabecera de cada panel de la vista dividida: el punto, el título, el filo y la marca de MultiExec.
    private var pintoresPanel: [() -> Void] = []
    private var halosPaneles: [Halo] = []
    /// Lo que se ve en cada panel mientras no tiene pestaña (`EmptyPane` del Mac).
    private var panelesLibres: [Grid] = []
    private var halosBotones: [Halo] = []
    /// Arrastrar los botones de la barra para cambiarlos de sitio (y de categoría), como en el Mac.
    private let arrastreBarra = ArrastreOrden(horizontal: true)
    private var elementosBarra: [(vista: FrameworkElement, clave: AnyHashable)] = []

    /// Lo último que ha pasado, como `AppModel.status` del Mac: no se ve en la barra de estado; sólo lo importante
    /// (✗ errores, 🔑 contraseñas, ⎋ cortes, ⬆ versiones: `StatusNotice`) sale un momento como aviso. Lo demás va al registro.
    var estado: String {
        get { ultimoEstado }
        set {
            ultimoEstado = newValue
            guard !newValue.isEmpty else { return }
            DebugLog.log("estado", newValue)
            if StatusNotice.isImportant(newValue) { mostrarAviso(newValue) }
        }
    }

    /// El aviso pasajero (se va solo a los ~4 s; un clic lo quita), con el color del tema: borde rojo si es un error.
    private func mostrarAviso(_ texto: String) {
        let e = estilo
        avisoTexto.text = texto
        avisoTexto.foreground = e.texto
        avisoBorde.background = e.barra
        avisoBorde.cornerRadius = EstiloMac.radio(e.tema.cornerRadius ?? 8)
        avisoBorde.borderBrush = EstiloMac.pincel(texto.hasPrefix("✗") ? e.tema.bad : e.tema.accent2, alfa: 0.7)
        avisoBorde.visibility = .visible
        avisoGeneracion += 1
        let generacion = avisoGeneracion
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            _ = try? self?.window?.dispatcherQueue?.tryEnqueue { [weak self] in
                if self?.avisoGeneracion == generacion { self?.avisoBorde.visibility = .collapsed }
            }
        }
    }
    /// El tema con el que se dibujó el marco (nil: aún no): sólo se rehace al cambiarlo.
    var temaMarco: Theme?
    var fuenteMarco: String?
    private let aparienciaWindows = UISettings()
    private var botonesPorGruposAplicado: Bool?
    /// Ya se ha preguntado (o la cierra la app para actualizarse): al cerrar no se vuelve a preguntar.
    private var cerrandoSinPreguntar = false
    private let pestanasGuardadas = OpenTabsStore()
    /// «--ventana <id>»: la copia arrancada para reabrir una ventana guardada.
    private static let ventanaPedida: String? = {
        let argumentos = CommandLine.arguments
        guard let i = argumentos.firstIndex(of: "--ventana"), argumentos.indices.contains(i + 1),
              UUID(uuidString: argumentos[i + 1]) != nil else { return nil }
        return argumentos[i + 1]
    }()
    /// Quién es esta copia en abiertas.json.
    private let idVentana = NetDeckWindows.ventanaPedida ?? UUID().uuidString
    private var ventanaPropia: OpenWindows.Window?
    /// Lo de la última vez, mientras no se reabra.
    private var quedaron = OpenWindows()
    private var ultimoGuardado: [OpenWindows.Window] = []
    private var guardando = false
    /// El último clic en una sesión de la barra lateral (`esSegundoClic`).
    private var ultimoClicSesion: (punto: POINT, cuando: UInt64)?
    /// Lo que decide si cierra cada pestaña suelta, hasta que su ventana existe y se puede vigilar por Win32.
    private var guardiaSuelta: [ObjectIdentifier: () -> Bool] = [:]
    /// Las sueltas que ya han dicho que sí a cerrarse.
    private var cierresConfirmados: Set<ObjectIdentifier> = []
    /// Ajustes, Botones, Macros…: las hojas del Mac.
    private let tarjeta = TarjetaEmergente()
    /// Lo que se abre encima de una hoja (o solo): una contraseña, un color, los huecos de un botón.
    let subhoja = TarjetaEmergente()
    private lazy var brilloAsistente = MainActor.assumeIsolated {
        BrilloControles(asistente.view, mientras: asistente.view) { [weak self] in self?.estilo }
    }
    /// Con una hoja o una pregunta delante.
    var hayEmergente: Bool { tarjeta.abierta || subhoja.abierta || Pregunta.principal.abierta }

    override func onLaunched(_ args: LaunchActivatedEventArgs) {
        let window = Window()
        self.window = window
        window.title = "Terminal NetDeck"
        // (sin el corrector de Windows, como en el Mac: subrayaba en rojo usuarios, equipos y órdenes. Aquí, por donde pasa
        // el foco, vale para todas las casillas)
        FocusManager.gettingFocus.addHandler { _, e in (e?.newFocusedElement as? TextBox)?.isSpellCheckEnabled = false }

        MainActor.assumeIsolated {
            tunnelManager = TunnelManager()
            tunnelManager.onChange = { [weak self] id, state in self?.tunnelChanged(id, state) }
            tunnelManager.onSaved = { [weak self] aviso in self?.onUI { $0.estado = aviso } }
            if isDemo {
                sessions.loadSamples()
                library.sessions = sessions.profiles.map(NetDeckWindows.editable(from:))
            } else if FileManager.default.fileExists(atPath: SessionFile.defaultURL.path) {
                SessionFile.repairPermissions()
                sessions.load(from: SessionFile.defaultURL)
            } else {
                sessions.load()
            }
        }

        // Marco como el del Mac: arriba las pestañas y los iconos (en la barra de título), debajo los botones de
        // órdenes, en medio la barra lateral y el terminal, y abajo la barra de estado.
        window.extendsContentIntoTitleBar = true
        // (filas: barra superior, botones «arriba», centro, botones «abajo», estado)
        for alto in [GridUnitType.auto, .auto, .star, .auto, .auto] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            marco.rowDefinitions.append(fila)
        }

        // Arriba del todo, la barra de menús del Mac con los botones de Windows a su derecha; debajo, como en el Mac, la
        // fila de 38 con las pestañas y los iconos.
        barraSuperior.height = 38
        for unidad in [GridUnitType.star, .auto] {
            let columna = ColumnDefinition()
            columna.width = GridLength(value: 1, gridUnitType: unidad)
            barraSuperior.columnDefinitions.append(columna)
        }
        tabs.orientation = .horizontal
        tabs.spacing = 4
        tabs.verticalAlignment = .center
        // (sitio arriba y abajo para el halo de la elegida: la barra mide 38 y las pestañas, 29. A los lados, como el Mac,
        // se corta donde acaba la tira: con un margen de 4 px se veía un canto)
        tabs.padding = Thickness(left: 0, top: 4, right: 0, bottom: 4)
        tabsScroll.content = tabs
        tabsScroll.horizontalScrollBarVisibility = .hidden
        tabsScroll.verticalScrollBarVisibility = .disabled
        tabsScroll.verticalAlignment = .center
        tabsScroll.horizontalAlignment = .left
        tabsScroll.margin = Thickness(left: 10, top: 0, right: 12, bottom: 0)
        tabsScroll.horizontalScrollMode = .enabled
        tabsScroll.pointerWheelChanged.addHandler { [weak self] _, args in
            guard let self, let args, tabsScroll.scrollableWidth > 0,
                  let punto = try? args.getCurrentPoint(tabsScroll) else { return }
            let delta = Double(punto.properties.mouseWheelDelta)
            guard delta != 0 else { return }
            let destino = min(tabsScroll.scrollableWidth,
                              max(0, tabsScroll.horizontalOffset - delta * 0.75))
            _ = try? tabsScroll.changeView(destino, nil, nil, true)
            args.handled = true
        }
        configurarArrastrePestanas()
        let titulo = Grid()
        titulo.height = 32                                       // (lo que miden los botones de Windows)
        for ancho in [GridLength(value: 1, gridUnitType: .auto), GridLength(value: 1, gridUnitType: .star),
                      GridLength(value: 140, gridUnitType: .pixel)] {
            let columna = ColumnDefinition()
            columna.width = ancho
            titulo.columnDefinitions.append(columna)
        }
        barraMenus.view.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0)
        barraMenus.alCerrar = { [weak self] in self?.volverAlTerminal() }
        let arrastre = Grid()
        arrastre.background = estilo.transparente
        Grid.setColumn(arrastre, Int32(1))
        titulo.children.append(barraMenus.view)
        titulo.children.append(arrastre)
        iconos.orientation = .horizontal
        iconos.spacing = 6
        iconos.verticalAlignment = .center
        iconos.margin = Thickness(left: 6, top: 0, right: 10, bottom: 0)
        Grid.setColumn(tabsScroll, Int32(0))
        Grid.setColumn(iconos, Int32(1))
        barraSuperior.children.append(tabsScroll)
        barraSuperior.children.append(iconos)
        barraSuperior.sizeChanged.addHandler { [weak self] _, _ in self?.ajustarAnchoPestanas() }
        iconos.sizeChanged.addHandler { [weak self] _, _ in self?.ajustarAnchoPestanas() }
        try? window.setTitleBar(arrastre)
        let superior = StackPanel()
        superior.children.append(titulo)
        superior.children.append(barraSuperior)
        bordeSuperior.child = superior
        bordeSuperior.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 2)

        // Botones de órdenes (botones.txt): desplegable del grupo, sus botones y el lápiz para editarlos.
        let colChips = ColumnDefinition()
        colChips.width = GridLength(value: 1, gridUnitType: .star)
        let colLapiz = ColumnDefinition()
        colLapiz.width = GridLength(value: 1, gridUnitType: .auto)
        barraBotonesGrid.columnDefinitions.append(colChips)
        barraBotonesGrid.columnDefinitions.append(colLapiz)
        barraBotonesGrid.height = 32
        barraBotonesGrid.margin = Thickness(left: 10, top: 0, right: 10, bottom: 0)
        barraBotonesFondo.child = barraBotonesGrid
        barraBotonesFondo.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 1)
        archivoBotones = isDemo ? ButtonFile.samples : leerBotones()

        // Rejilla central: barra lateral | area principal
        let root = Grid()
        colLateral.width = GridLength(value: 268, gridUnitType: .pixel)
        let colPrincipal = ColumnDefinition()
        colPrincipal.width = GridLength(value: 1, gridUnitType: .star)
        root.columnDefinitions.append(colLateral)
        root.columnDefinitions.append(colPrincipal)

        // Barra lateral: buscador, sesiones por carpetas y pie de iconos
        buscarSesion.view.margin = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        buscarSesion.caja.textChanged.addHandler { [weak self] _, _ in self?.buildSidebar() }
        sidebar.orientation = .vertical
        sidebar.spacing = 1
        sidebar.margin = Thickness(left: 6, top: 0, right: 6, bottom: 12)
        let sideScroll = ScrollViewer()
        sideScroll.content = sidebar
        sideScroll.verticalScrollBarVisibility = .auto
        sideScroll.horizontalScrollBarVisibility = .disabled
        pieLateral.columnSpacing = 3
        pieLateral.margin = Thickness(left: 8, top: 0, right: 8, bottom: 0)
        pieLateral.height = 37
        pieBorde.child = pieLateral
        pieBorde.borderThickness = Thickness(left: 0, top: 1, right: 0, bottom: 0)
        let sideColumn = Grid()
        for alto in [GridUnitType.auto, .star, .auto] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            sideColumn.rowDefinitions.append(fila)
        }
        Grid.setRow(buscarSesion.view, Int32(0))
        Grid.setRow(sideScroll, Int32(1))
        Grid.setRow(pieBorde, Int32(2))
        Grid.setRow(haloPie, Int32(2))
        sideColumn.children.append(buscarSesion.view)
        sideColumn.children.append(sideScroll)
        sideColumn.children.append(pieBorde)
        sideColumn.children.append(haloPie)
        ladoBorde.child = sideColumn
        ladoBorde.borderThickness = Thickness(left: 0, top: 0, right: 1, bottom: 0)
        Grid.setColumn(ladoBorde, Int32(0))
        root.children.append(ladoBorde)

        // Area principal: el terminal (y los paneles, que lo tapan)
        let layout = Grid()
        layout.margin = Thickness(left: 6, top: 4, right: 4, bottom: 2)
        Grid.setColumn(layout, Int32(1))

        // Barra de estado: mensajes a la izquierda; el tema y la hora a la derecha, como en el Mac.
        let barraEstado = Grid()
        barraEstado.height = 26
        for ancho in [GridUnitType.star, .auto, .auto, .auto, .auto, .auto] {
            let columna = ColumnDefinition()
            columna.width = GridLength(value: 1, gridUnitType: ancho)
            barraEstado.columnDefinitions.append(columna)
        }
        marcaEstado.boton.verticalAlignment = .center
        marcaEstado.boton.margin = Thickness(left: 0, top: 0, right: 12, bottom: 0)
        marcaEstado.abrir = { [weak self] in self?.abrirRuta($0) }
        marcaEstado.mostrar = { ArchivosExplorador.mostrarEnExplorador($0) }
        marcaEstado.parar = { [weak self] in
            if let tab = self?.selected, tab.archivoRegistro != nil { self?.alternarRegistro(tab) }
        }
        barraEstado.children.append(marcaEstado.boton)
        etiquetas.orientation = .horizontal
        etiquetas.spacing = 14
        etiquetas.verticalAlignment = .center
        etiquetas.margin = Thickness(left: 0, top: 0, right: 14, bottom: 0)
        temaEtiqueta.fontSize = 10.5
        temaEtiqueta.fontWeight = FontWeight(weight: 500)
        temaEtiqueta.characterSpacing = 143                      // (1,5 px)
        temaEtiqueta.verticalAlignment = .center
        temaEtiqueta.margin = Thickness(left: 0, top: 0, right: 14, bottom: 0)
        reloj.fontSize = 10.5
        reloj.fontWeight = FontWeight(weight: 500)
        reloj.verticalAlignment = .center
        reloj.margin = Thickness(left: 0, top: 0, right: 12, bottom: 0)
        Grid.setColumn(marcaEstado.boton, 2)
        Grid.setColumn(etiquetas, 3)
        Grid.setColumn(temaEtiqueta, 4)
        Grid.setColumn(reloj, 5)
        barraEstado.children.append(etiquetas)
        barraEstado.children.append(temaEtiqueta)
        barraEstado.children.append(reloj)
        barraEstadoBorde.child = barraEstado
        barraEstadoBorde.borderThickness = Thickness(left: 0, top: 1, right: 0, bottom: 0)
        arrancarReloj()

        Grid.setRow(bordeSuperior, Int32(0))
        Grid.setRow(barraBotonesFondo, Int32(1))
        Grid.setRow(root, Int32(2))
        Grid.setRow(barraEstadoBorde, Int32(4))
        Grid.setRow(haloEstado, Int32(4))
        marco.children.append(bordeSuperior)
        marco.children.append(barraBotonesFondo)
        marco.children.append(root)
        marco.children.append(barraEstadoBorde)
        marco.children.append(haloEstado)
        marco.children.append(haloBotones)
        // El asistente tapa todo menos la barra de título (antes que la capa de emergentes: un aviso sale encima).
        let vistaAsistente = MainActor.assumeIsolated { asistente.view }
        Grid.setRow(vistaAsistente, Int32(1))
        Grid.setRowSpan(vistaAsistente, Int32(4))
        marco.children.append(vistaAsistente)
        Grid.setRow(brilloAsistente.capa, Int32(1))
        Grid.setRowSpan(brilloAsistente.capa, Int32(4))
        marco.children.append(brilloAsistente.capa)

        tarjeta.montar(en: marco, filas: 5, bajo: titulo.height) { [weak self] in self?.subhoja.abierta == true || Pregunta.principal.abierta }
        subhoja.montar(en: marco, filas: 5, bajo: titulo.height) { Pregunta.principal.abierta }
        // (pulsar fuera de los Ajustes los cierra, como en el Mac; lo demás no: se perdería lo escrito)
        tarjeta.alPulsarFuera = { [weak self] in
            MainActor.assumeIsolated {
                if let self, self.tarjeta.vista === self.ajustes.view { self.ajustes.ir(a: nil) }
            }
        }
        // El aviso pasajero: abajo a la derecha, encima del terminal y de la barra de estado (`StatusToast` del Mac).
        avisoTexto.fontSize = 11.5
        avisoTexto.fontWeight = FontWeight(weight: 500)
        avisoTexto.textWrapping = .wrap
        avisoTexto.maxLines = 2
        avisoTexto.textTrimming = .characterEllipsis
        avisoBorde.child = avisoTexto
        avisoBorde.maxWidth = 520
        avisoBorde.padding = Thickness(left: 12, top: 7, right: 12, bottom: 7)
        avisoBorde.margin = Thickness(left: 0, top: 0, right: 14, bottom: 34)
        avisoBorde.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        avisoBorde.horizontalAlignment = .right
        avisoBorde.verticalAlignment = .bottom
        avisoBorde.visibility = .collapsed
        avisoBorde.pointerPressed.addHandler { [weak self] _, args in
            args?.handled = true
            self?.avisoBorde.visibility = .collapsed
        }
        Grid.setRow(avisoBorde, Int32(1))
        Grid.setRowSpan(avisoBorde, Int32(4))
        marco.children.append(avisoBorde)
        Pregunta.principal.montar(en: marco, filas: 5)
        Pregunta.principal.alCerrar = { [weak self] in self?.focusTerminal() }
        AutomationProperties.setAutomationId(avisoTexto, "EstadoTerminal")
        updateSplitLayout()

        let columnaTerminal = ColumnDefinition()
        columnaTerminal.width = GridLength(value: 1, gridUnitType: .star)
        layout.columnDefinitions.append(columnaTerminal)
        let columnaExplorador = ColumnDefinition()
        columnaExplorador.width = GridLength(value: 1, gridUnitType: .auto)
        layout.columnDefinitions.append(columnaExplorador)
        let lateral = MainActor.assumeIsolated { lateralSFTP.view }
        Grid.setColumn(lateral, 1)
        layout.children.append(lateral)

        layout.children.append(terminalGrid)
        // (encima del terminal y sin ocultarlo: así su tamaño no cambia al salir y entrar)
        layout.children.append(portada.view)

        // Las hojas, con las medidas de las del Mac, y lo que hacen Ctrl+S y Esc en cada una.
        MainActor.assumeIsolated {
            tarjeta.añadir(ajustes.view, ancho: 1000, alto: 720, margen: 0, ajustes: true, campo: false,
                           guardar: { [weak self] in self?.ajustes.guardar() }, cancelar: { [weak self] in self?.ajustes.ir(a: nil) })
            tarjeta.añadir(gestor.view, ancho: 940, alto: 640, margen: 0,
                           guardar: { [weak self] in self?.gestor.atajoGuardar() }, cancelar: { [weak self] in self?.gestor.cerrar() })
            tarjeta.añadir(listas.view, ancho: 520, margen: 0) { [weak self] in self?.listas.cerrar() }
            subhoja.añadir(hojaCredencial.view, ancho: 540, alto: 460, margen: 0) { [weak self] in self?.hojaCredencial.cancelar() }
            subhoja.añadir(hojaCambioClave.view, ancho: 420, margen: 0) { [weak self] in self?.hojaCambioClave.cancelar() }
        }
        subhoja.añadir(selectorColor.view) { [weak self] in self?.selectorColor.cancelar() }
        MainActor.assumeIsolated {
            subhoja.añadir(editorRegla.view, ancho: 620, alto: 680, margen: 0,
                           guardar: { [weak self] in self?.editorRegla.guardar() }, cancelar: { [weak self] in self?.editorRegla.cancelar() })
        }
        subhoja.añadir(huecos.view, ancho: 520, margen: 0) { [weak self] in self?.huecos.onCancelar?() }
        tarjeta.añadir(panelMacros.view, ancho: 820, alto: 540, margen: 0,
                       guardar: { [weak self] in self?.panelMacros.saveDraft() }, cancelar: { [weak self] in self?.panelMacros.close() })
        tarjeta.añadir(tuneles.view, ancho: 860, alto: 560, margen: 0,
                       guardar: { [weak self] in self?.tuneles.saveDraft() }, cancelar: { [weak self] in self?.tuneles.close() })
        MainActor.assumeIsolated {
            tarjeta.añadir(buscarRegistros.view, ancho: 940, alto: 600, margen: 0) { [weak self] in self?.buscarRegistros.cerrar() }
            tarjeta.añadir(espacios.view, ancho: 720, alto: 480, margen: 0) { [weak self] in self?.showPanel(nil) }
        }
        tarjeta.añadir(hojaConexion.view, ancho: 440, margen: 0) { [weak self] in self?.showPanel(nil) }
        tarjeta.añadir(panelPegado.view) { [weak self] in self?.showPanel(nil) }
        tuneles.persist = !isDemo
        tuneles.onClose = { [weak self] in self?.showPanel(nil) }
        tuneles.sessionNames = { [weak self] in
            guard let self else { return [] }
            return MainActor.assumeIsolated {
                self.sessions.profiles.filter { $0.transport == .ssh || $0.transport == .sftp }.map(\.name)
            }
        }
        tuneles.stateOf = { [weak self] id in
            guard let self else { return .stopped }
            return MainActor.assumeIsolated { self.tunnelManager.state(id) }
        }
        tuneles.onStart = { [weak self] tunnel in self?.startTunnel(tunnel) }
        tuneles.onStop = { [weak self] id in self?.stopTunnel(id) }
        tuneles.onForget = { [weak self] id in
            Task { [weak self] in await self?.tunnelManager.forget(id) }
        }
        panelPegado.alCerrar = { [weak self] in self?.showPanel(nil) }
        panelPegado.alPegar = { [weak self] in self?.aceptarPegado($0) }
        panelPegado.alEnviar = { [weak self] texto, confirmadas, aTodas in
            self?.showPanel(nil)
            Task { @MainActor in await self?.automatismos.paste(texto, allowDangerous: confirmadas, toAll: aTodas) }
        }
        huecos.onCancelar = { [weak self] in self?.mostrarSubhoja(nil) }
        arrastreBarra.elementos = { [weak self] in self?.elementosBarra ?? [] }
        arrastreBarra.alSoltar = { [weak self] desde, sobre in
            guard let desde = desde.base as? CommandButton.ID, let sobre = sobre.base as? CommandButton.ID else { return }
            self?.reordenarBarra { $0.moveButton(desde, onto: sobre) }
        }
        panelMacros.onClose = { [weak self] in self?.showPanel(nil) }
        panelMacros.onLoad = { [weak self] in
            guard let self, !isDemo else { return (self?.macrosDemo ?? MacroLibrary(), nil) }
            let r = MacroLibrary.load()
            let ignoradas = r.warnings.isEmpty ? nil : L("\(r.warnings.count) ignoradas: ") + r.warnings.prefix(2).joined(separator: " · ")
            return (r.library, r.error ?? ignoradas)
        }
        panelMacros.onStore = { [weak self] nueva in self?.guardarMacros(nueva) }
        panelMacros.takeDraft = { [weak self] in self?.auto { a in defer { a.macroDraft = nil }; return a.macroDraft } ?? nil }
        panelMacros.keepDraft = { [weak self] macro in self?.auto { $0.macroDraft = macro } }
        panelMacros.onPlay = { [weak self] macro, todas in self?.reproducir(macro, todas: todas) }
        panelMacros.onRecord = { [weak self] in self?.auto { $0.toggleRecording() } }
        panelMacros.isRecording = { [weak self] in self?.auto { $0.recording != nil } == true }
        panelMacros.activeTab = { [weak self] in self?.selected?.title }
        panelMacros.multiExecOn = { [weak self] in self?.multiActivo == true }
        hojaConexion.onClose = { [weak self] in self?.showPanel(nil) }
        // Como quickConnect del Mac: por un salto, una sesión por su nombre o usuario@equipo[:puerto].
        hojaConexion.onConectar = { [weak self] equipo, salto, usuario, transport in
            guard let self else { return }
            self.showPanel(nil)
            self.conectarRapido(equipo, salto: salto, usuario: usuario, transport: transport)
        }
        portada.alConectar = { [weak self] in self?.conectarRapido($0, salto: $1) }
        portada.alAbrir = { [weak self] in _ = self?.openProfile($0) }
        vigilarCierre()

        root.children.append(layout)
        Grid.setColumn(haloLado, Int32(0))
        root.children.append(haloLado)                        // (encima del área principal, en la que entra su halo)
        // Atajos: en la fase de tunel (previewKeyDown), antes de que el terminal reciba la tecla.
        marco.previewKeyDown.addHandler { [weak self] _, args in
            // (con una pregunta delante, las teclas son suyas)
            guard let self, let args, !Pregunta.principal.abierta else { return }
            let tecla = args.key.rawValue
            let hoja = subhoja.abierta ? subhoja : tarjeta
            if tecla == 27, hoja.abierta {
                args.handled = true
                return hoja.cancelar()
            }
            if tecla == 0x53, hoja.abierta, GetKeyState(Int32(VK_CONTROL)) < 0, GetKeyState(Int32(VK_MENU)) >= 0 {
                args.handled = true
                return hoja.guardar()
            }
            // (Alt solo abre la barra de menús, como en cualquier app de Windows; AltGr llega como Ctrl+Alt)
            altSolo = tecla == Int32(VK_MENU) && GetKeyState(Int32(VK_CONTROL)) >= 0
            if tecla == 13, GetKeyState(Int32(VK_MENU)) < 0, GetKeyState(Int32(VK_CONTROL)) >= 0,
               selected?.perfil.optionAsMeta != true {
                alternarPantallaCompleta()
                args.handled = true
                return
            }
            guard self.shortcut(tecla) else { return }
            args.handled = true
        }
        marco.previewKeyUp.addHandler { [weak self] _, args in
            guard let self, let args, args.key.rawValue == Int32(VK_MENU), altSolo else { return }
            altSolo = false
            args.handled = true
            barraMenus.abrir(0)
        }
        window.content = marco
        rootView = marco
        settings.windowsClaro = windowsEnClaro()
        settings = settings.conTamanoDelTema()
        aparienciaWindows.colorValuesChanged.addHandler { [weak self] _, _ in
            self?.onUI { app in
                let claro = app.windowsEnClaro()
                guard app.settings.windowsClaro != claro else { return }
                var nuevos = app.settings
                nuevos.windowsClaro = claro
                app.saveAjustes(nuevos)
            }
        }
        applySettings(settings)
        vigilarAutomatismos()
        let maximizada = prepararReapertura()
        do {
            try window.activate()
            vigilarCierreWin32()
            if maximizada, let principal = VentanaWin32.principal() { VentanaWin32.maximizar(principal) }
            MainActor.assumeIsolated { credenciales.start() }
            vigilarCredenciales()
            // Primera vez: sin sesiones guardadas y sin haber visto el asistente (nunca en la demo).
            // NETDECK_ASISTENTE=1 lo fuerza para probarlo, sin marcarlo como visto.
            let forced = ProcessInfo.processInfo.environment["NETDECK_ASISTENTE"] == "1"
            let firstRun = !isDemo && !AppDefaults.shared.bool(forKey: "ndAsistenteVisto")
                && MainActor.assumeIsolated { sessions.profiles.isEmpty }
            // (con el asistente, la terminal no se abre hasta terminarlo: que no se vea detrás)
            if let ventanaPropia {
                for ruta in ventanaPropia.tabs { _ = open(ruta) }
            } else if firstRun || forced {
                showAsistente(markSeen: !forced) { $0.abrirInicio() }
            } else {
                abrirInicio()
                // (tras actualizarse, las pestañas vuelven solas)
                if pestanasGuardadas.consumeReopenRequest(), !quedaron.isEmpty { reabrir() }
            }
            avisarSiNoSeActualizo()
            vigilarActualizaciones()
            accionDeDemo()
        } catch {
            print(error.localizedDescription)
        }
    }

    /// Al arrancar (Ajustes → General): la sesión de inicio y, si no hay otras pestañas, la terminal local.
    private func abrirInicio() {
        if !settings.sesionInicio.isEmpty,
           let inicio = MainActor.assumeIsolated({ sessions.profiles.first { $0.name == settings.sesionInicio } }) {
            openProfile(inicio)
        }
        // (la demo abre la suya en todos los casos con acción; sin acción, la portada, como la del Mac)
        let enDemo = isDemo && !(ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT_ACTION"] ?? "").isEmpty
        if terminals.isEmpty, settings.terminalLocalInicio || enDemo { open(.local()) }
        actualizarPortada()
    }

    override func onShutdown() {
        cortarTodo()
        todas.forEach { $0.close() }
        MainActor.assumeIsolated {
            lateralSFTP.cerrarTodo()
            tunnelManager.stopAll()
        }
    }

    // MARK: - marco como el del Mac

    /// Colores del tema en el marco y todo lo que se dibuja con ellos (iconos, pestañas, barra lateral, botones).
    func aplicarMarco(_ tema: Theme, fuente: String) {
        estilo = EstiloMac(tema: tema)
        EstiloMac.actual = estilo
        let fuenteVieja = EstiloMac.fuenteInterfaz.source
        EstiloMac.fuenteInterfaz = Arranque.familia(fuente)
        let e = estilo
        marco.background = e.fondo
        marco.requestedTheme = ElementTheme(rawValue: e.tema.isLight ? 1 : 2)
        // Todos los controles de WinUI (botones, campos, desplegables, interruptores, casillas, menús) con los colores
        // del tema, como los controles «themed» del Mac, y no con los de Windows: se cambian los recursos en el marco.
        if let recursos = marco.resources { e.vestirControles(recursos) }
        // (y la letra nueva en lo que ya está en pantalla: el recurso sólo lo leen los controles que se creen después)
        if fuenteVieja != EstiloMac.fuenteInterfaz.source {
            EstiloMac.cambiarFuente(en: marco, de: fuenteVieja, a: EstiloMac.fuenteInterfaz)
            for separada in ventanasPestana.values {
                if let contenido = separada.window.content { EstiloMac.cambiarFuente(en: contenido, de: fuenteVieja, a: EstiloMac.fuenteInterfaz) }
            }
        }
        bordeSuperior.background = e.barra
        bordeSuperior.borderBrush = e.pestana
        barraBotonesFondo.background = e.barra
        ladoBorde.background = e.barra
        for tab in todas { tab.explorador?.aplicarEstilo() }
        MainActor.assumeIsolated { lateralSFTP.aplicarEstilo() }
        e.separador(ladoBorde, banda: haloLado, orilla: .derecha)
        e.separador(pieBorde, banda: haloPie, orilla: .arriba)
        barraEstadoBorde.background = e.barra
        // (`NeonLine` del Mac: la línea al 35 % y su halo al 60 %, radio 3)
        barraEstadoBorde.borderBrush = EstiloMac.pincel(e.tema.accent2, alfa: 0.35)
        e.lineaNeon(haloEstado, color: e.acento2.color)
        buscarSesion.vestir(e)
        temaEtiqueta.foreground = e.apagado
        temaEtiqueta.text = e.tema.name.uppercased()
        reloj.foreground = e.acento
        reloj.text = e.tema.clockText()
        refrescarEtiquetas()
        tarjeta.vestir(e)
        subhoja.vestir(e)
        if hayAsistente { MainActor.assumeIsolated { asistente.vestir() } }
        if let barra = window?.appWindow?.titleBar {
            barra.buttonForegroundColor = EstiloMac.color(e.tema.text)
            barra.buttonInactiveForegroundColor = EstiloMac.color(e.tema.dim)
            barra.buttonBackgroundColor = Color(a: 0, r: 0, g: 0, b: 0)
            barra.buttonHoverBackgroundColor = EstiloMac.color(e.tema.panel)
        }
        prepararBarraMenus()
        construirIconos()
        construirPie()
        construirBarraBotones()
        construirPestanas()
        buildSidebar()
    }

    func showBuscarRegistros() {
        estado = ""
        MainActor.assumeIsolated {
            buscarRegistros.mostrar()
            showPanel(buscarRegistros.view)
        }
    }

    /// Como «Nueva ventana» (⌘N) del Mac: otra ventana con sus propias pestañas (otra instancia; los ajustes y las
    /// sesiones son los mismos archivos).
    func nuevaVentana(argumentos: String = "") {
        let exe = Array(CommandLine.arguments[0].utf16) + [0]
        let verbo = Array("open".utf16) + [0]
        let parametros = Array(argumentos.utf16) + [0]
        _ = exe.withUnsafeBufferPointer { exe in
            verbo.withUnsafeBufferPointer { verbo in
                parametros.withUnsafeBufferPointer { parametros in
                    ShellExecuteW(nil, verbo.baseAddress, exe.baseAddress, parametros.baseAddress, nil, SW_SHOWNORMAL)
                }
            }
        }
    }

    /// «Mostrar en Finder» del Mac: el Explorador con el archivo elegido.
    func mostrarEnExplorador(_ url: URL) { ArchivosExplorador.mostrarEnExplorador(url) }

    func abrirGrupo(_ path: String, perfiles: [SessionProfile], dividir: Bool = true) {
        let n = perfiles.count
        guard n > 8 else { return abrirTodas(perfiles, dividir: dividir) }
        Task { @MainActor [weak self] in
            guard await Pregunta.principal.confirmar(L("¿Abrir las \(n) sesiones de «\(L(nombre: path))»?"),
                                                     L("Cada una en su pestaña (también las de sus subcarpetas)."),
                                                     ok: L("Abrir las \(n)"), id: "AbrirGrupo") else { return }
            self?.abrirTodas(perfiles, dividir: dividir)
        }
    }

    private func abrirTodas(_ perfiles: [SessionProfile], dividir: Bool) {
        let antes = terminals.count
        for perfil in perfiles { openProfile(perfil) }
        guard dividir, terminals.count - antes > 1 else { return }
        let abiertas = Array(terminals.dropFirst(antes))
        mostrarDivision(abiertas, modo: abiertas.count <= 4 ? .grid4 : .grid, activa: abiertas[0])
    }

    private func construirPie() {
        let e = estilo
        pieLateral.children.clear()
        pieLateral.columnDefinitions.clear()
        // (4 botones, el origen de las sesiones, que estira, y «Recargar» y «Mostrar en el Explorador» a la derecha)
        for unidad in [GridUnitType.auto, .auto, .auto, .auto, .star, .auto, .auto] {
            let columna = ColumnDefinition()
            columna.width = GridLength(value: 1, gridUnitType: unidad)
            pieLateral.columnDefinitions.append(columna)
        }
        let botones: [(String, String, String, () -> Void)] = [
            (Glifo.mas, L("Nueva sesión"), "NuevaSesion", { [weak self] in self?.newSession() }),
            (Glifo.deslizadores, L("Gestionar sesiones y grupos"), "GestionarSesiones", { [weak self] in self?.showGestorSesiones() }),
            (Glifo.importar, L("Importar de SecureCRT, MobaXterm, PuTTY, CSV…"), "ImportarSesiones",
             { [weak self] in self?.showGestorSesiones(.importing) }),
            (Glifo.lista, L("Listas de equipos: la misma orden en muchos equipos por un salto (Ctrl+Mayús+L)"), "ListasEquipos",
             { [weak self] in self?.mostrarListas() }),
            (Glifo.recargar, L("Recargar el ssh_config (Ctrl+Alt+Mayús+R)"), "RecargarSesiones",
             { [weak self] in self?.recargarSesiones() }),
            (Glifo.carpetaAbierta, L("Mostrar el archivo de sesiones en el Explorador"), "MostrarArchivoSesiones",
             { [weak self] in self?.mostrarArchivoSesiones() }),
        ]
        origenSesiones.fontFamily = EstiloMac.fuenteInterfaz
        origenSesiones.fontSize = 10
        origenSesiones.foreground = e.apagado
        origenSesiones.verticalAlignment = .center
        origenSesiones.textTrimming = .characterEllipsis
        var elementos: [FrameworkElement] = botones.map { glifo, ayuda, id, accion in
            e.botonIcono(glifo, ayuda: ayuda, id: id, accion: accion)
        }
        elementos.insert(origenSesiones, at: 4)
        colocar(elementos, en: pieLateral)
        actualizarOrigenSesiones()
    }

    /// Botones de órdenes del grupo elegido, como la barra del Mac (el desplegable cambia de grupo).
    func construirBarraBotones() {
        let e = estilo
        barraBotonesGrid.children.clear()
        halosBotones = []
        elementosBarra = []
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 5
        fila.verticalAlignment = .center
        fila.padding = Thickness(left: 0, top: 5, right: 0, bottom: 5)     // (sitio para el halo: la barra mide 32)
        let grupos = archivoBotones.groups
        if let actual = grupoBotones.flatMap({ grupos.contains($0) ? $0 : nil }) ?? grupos.first {
            grupoBotones = actual
            let selector = Button()
            let contenido = StackPanel()
            contenido.orientation = .horizontal
            contenido.spacing = 5
            contenido.children.append(EstiloMac.icono(Glifo.menu, tamano: 11, color: e.sobrePestana))
            contenido.children.append(EstiloMac.letra(actual, tamano: 11, peso: 700, color: e.sobrePestana))
            contenido.children.append(EstiloMac.icono(Glifo.flechaAbajo, tamano: 8, color: e.sobrePestana))
            selector.content = contenido
            e.plano(selector, fijo: e.pestana)
            selector.height = 22
            selector.padding = Thickness(left: 9, top: 0, right: 9, bottom: 0)
            selector.cornerRadius = EstiloMac.radio(e.tema.style == .neon ? 3 : 6)
            selector.margin = Thickness(left: 0, top: 0, right: 1, bottom: 0)
            ToolTipService.setToolTip(selector, L("Cambiar de grupo de botones"))
            AutomationProperties.setAutomationId(selector, "Botones_Grupo")
            AutomationProperties.setName(selector, actual)
            selector.flyout = menu { $0.opcionesCategorias() }
            // (sin «Por grupos», todos los botones seguidos y sin desplegable)
            if settings.botonesPorGrupos { fila.children.append(selector) }
            for boton in archivoBotones.buttons where !settings.botonesPorGrupos || boton.group == actual {
                let chip = chipBoton(boton, estilo: e)
                fila.children.append(chip.vista)
                elementosBarra.append((chip.vista, AnyHashable(boton.id)))
            }
        } else {
            fila.children.append(EstiloMac.letra(L("Aquí puedes tener órdenes a un clic (por ejemplo, «show interfaces»). Pulsa ✎ para crear una."), tamano: 10.5, color: e.apagado))
        }
        let desliza = ScrollViewer()
        desliza.content = fila
        desliza.horizontalScrollBarVisibility = .hidden
        desliza.verticalScrollBarVisibility = .disabled
        desliza.verticalAlignment = .center
        let lapiz = e.botonIcono(Glifo.editar, ayuda: L("Editar los botones"), id: "Botones") { [weak self] in
            self?.showAjustes("botones")
        }
        Grid.setColumn(desliza, Int32(0))
        Grid.setColumn(lapiz, Int32(1))
        barraBotonesGrid.children.append(desliza)
        barraBotonesGrid.children.append(lapiz)
    }

    /// Un botón de la barra como el `CommandChip` del Mac: el nombre (y su tecla) en el color del modo sobre el panel; con
    /// el ratón encima se rellena de ese color con su halo. Clic derecho: «Editar…», «Copiar la orden» y «Mover a la
    /// categoría». Se arrastra para cambiarlo de sitio (`arrastreBarra`).
    private func chipBoton(_ boton: CommandButton, estilo e: EstiloMac) -> Halo {
        let tono = boton.tint(in: estilo.tema)
        let esquina = e.tema.style == .neon ? 3.0 : 6.0
        let color = EstiloMac.pincel(tono), legible = EstiloMac.pincel(tono.readable)
        let contenido = StackPanel()
        contenido.orientation = .horizontal
        contenido.spacing = 5
        let nombre = EstiloMac.letra(boton.name, tamano: 11, peso: 600, color: color)
        contenido.children.append(nombre)
        var tecla: TextBlock?
        var marcoTecla: Border?
        if let k = boton.hotkey {
            let t = EstiloMac.letra(CommandButton.keyName(k), tamano: 8.5, peso: 700, color: color)
            t.opacity = 0.75
            let marco = Border()
            marco.child = t
            marco.padding = Thickness(left: 3, top: 0, right: 3, bottom: 0)
            marco.cornerRadius = EstiloMac.radio(3)
            marco.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
            marco.borderBrush = EstiloMac.pincel(tono, alfa: 0.5)
            marco.verticalAlignment = .center
            contenido.children.append(marco)
            tecla = t
            marcoTecla = marco
        }
        let chip = Button()
        chip.content = contenido
        chip.background = e.panel(alfa: 0.55)
        chip.borderBrush = EstiloMac.pincel(tono, alfa: 0.35)
        chip.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        chip.cornerRadius = EstiloMac.radio(esquina)
        chip.height = 22
        chip.padding = Thickness(left: 9, top: 0, right: 9, bottom: 0)
        EstiloMac.conservarColores(chip, encima: color, pulsado: color, borde: color)
        ToolTipService.setToolTip(chip, ayudaBoton(boton))
        AutomationProperties.setName(chip, boton.name)
        chip.click.addHandler { [weak self] _, _ in
            guard let self, !self.arrastreBarra.acabaDeArrastrar else { return }
            self.auto { $0.run(boton) }
        }
        chip.contextFlyout = menu { $0.opcionesBoton(boton) }
        let halo = Halo(envolviendo: chip)
        halosBotones.append(halo)
        let normal = e.panel(alfa: 0.55), borde = EstiloMac.pincel(tono, alfa: 0.35), bordeTecla = EstiloMac.pincel(tono, alfa: 0.5)
        chip.pointerEntered.addHandler { [weak halo, weak chip] _, _ in
            chip?.background = color
            chip?.borderBrush = color
            nombre.foreground = legible
            tecla?.foreground = legible
            marcoTecla?.borderBrush = legible
            if let halo { e.halo(para: halo, color: EstiloMac.color(tono), opacidad: 0.5, radio: 5) }
        }
        chip.pointerExited.addHandler { [weak halo, weak chip] _, _ in
            chip?.background = normal
            chip?.borderBrush = borde
            nombre.foreground = color
            tecla?.foreground = color
            marcoTecla?.borderBrush = bordeTecla
            if let halo { e.halo(para: halo, color: EstiloMac.color(tono), opacidad: 0.5, radio: 5, encendido: false) }
        }
        return halo
    }

    /// Lo que se enseña al pasar el ratón, como en el Mac: de una contraseña, sólo su nombre si está en el Llavero (lo
    /// demás podría ser la contraseña escrita a la vista).
    private func ayudaBoton(_ boton: CommandButton) -> String {
        let guardadas = MainActor.assumeIsolated { credenciales.names }
        func nombrada(_ n: String) -> String { guardadas.contains(n) ? L("contraseña «\(n)»") : "••••" }
        let detalle: String
        switch boton.mode {
        case .clave: detalle = L("escrita en el botón")
        case .pass: detalle = nombrada(boton.command)
        case .login:
            if let p = CommandButton.loginParts(boton.command) { detalle = "\(p.user) / \(nombrada(p.credential))" } else { detalle = "••••" }
        default: detalle = boton.command
        }
        return "\(boton.mode.title): \(detalle)" + (multiActivo ? L(" · en todas (MultiExec)") : "")
    }

    /// Arrastrar en la barra o «Mover a la categoría»: se guarda al momento, como `saveButtonOrder` del Mac. No se toca si
    /// botones.txt tiene líneas mal escritas o si ha cambiado por fuera.
    func reordenarBarra(_ cambio: (inout ButtonFile) -> Bool) {
        guard archivoBotones.problems.isEmpty else {
            estado = L("✗ botones.txt tiene líneas mal escritas: arréglalas en Ajustes → Botones para poder ordenar arrastrando")
            return
        }
        do {
            // (en demo no se guarda en disco: lo de memoria manda y no se compara)
            let enDisco = leerBotones()
            guard enDisco.render() == archivoBotones.render() else {
                archivoBotones = enDisco
                construirBarraBotones()
                estado = L("El archivo de botones cambió. Vuelve a intentarlo.")
                return
            }
            var file = archivoBotones
            guard cambio(&file) else { return }
            if !isDemo { try file.save() }
            archivoBotones = file
            construirBarraBotones()
        } catch {
            ErrorLog.error("botones", "ordenar: \(error.localizedDescription)")
            estado = "\u{2717} " + error.localizedDescription
        }
    }

    /// Al cambiar el sitio de la tira: todas a su nuevo ancho y con el título vuelto a cortar.
    private func ajustarAnchoPestanas() {
        let ancho = anchoDeCadaPestana()
        guard ancho != anchoPestana else { return }
        anchoPestana = ancho
        for boton in botonesPestana { boton.width = ancho }
        for pintar in pintoresPestana.values { pintar() }
    }

    /// Todas igual de anchas, entre 96 y 200, para que quepan (`TopBar.row` del Mac); si ni a 96 caben, la tira se
    /// desplaza.
    private func anchoDeCadaPestana() -> Double {
        guard barraSuperior.actualWidth > 0, !terminals.isEmpty else { return anchoPestana }
        var sitio = max(96, barraSuperior.actualWidth - iconos.actualWidth - 38)      // (38: los márgenes de las dos)
        if panelDividido || vistaGuardada != nil, let vista = tabs.children.first as? FrameworkElement {
            try? vista.measure(Size(width: 10000, height: 100))
            sitio -= Double(vista.desiredSize.width) + tabs.spacing
        }
        let n = Double(terminals.count)
        return min(200, max(96, ((sitio - tabs.spacing * (n - 1)) / n).rounded(.down)))
    }

    func alternarLateral() {
        settings.listaSesiones.toggle()
        if !isDemo { settings.guardar() }
        mostrarLateral(settings.listaSesiones)
        actualizarIconosActivos()
        resize()
    }

    private func mostrarLateral(_ visible: Bool) {
        colLateral.width = GridLength(value: visible ? 268 : 0, gridUnitType: .pixel)
        ladoBorde.visibility = visible ? .visible : .collapsed
        haloLado.visibility = visible && estilo.brilla ? .visible : .collapsed
    }

    private func arrancarReloj() {
        actualizarReloj()
        Task { [weak self] in
            while true {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard let self else { return }
                _ = try? self.window?.dispatcherQueue?.tryEnqueue { [weak self] in self?.actualizarReloj() }
            }
        }
    }

    private func actualizarReloj() {
        // (con el formato de cada tema, como el Mac: hay temas con segundos fuera, con la fecha o al estilo militar)
        reloj.text = estilo.tema.clockText()
        refrescarEtiquetas()
    }

    /// Las etiquetas de la barra de estado, las del `StatusBar` del Mac: la versión nueva (clic para verla), MultiExec con
    /// cuántas pestañas recibe, las contraseñas bloqueadas (clic para desbloquearlas) y cómo se escriben las demás.
    func refrescarEtiquetas() {
        let e = estilo
        marcaEstado.marcar(selected?.archivoRegistro)
        etiquetas.children.clear()
        func poner(_ texto: String, _ color: RGB, ayuda: String, accion: @escaping () -> Void) {
            let boton = Button()
            e.plano(boton)
            boton.minHeight = 0
            boton.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            boton.allowFocusOnInteraction = false
            boton.content = e.etiqueta(texto, color)
            EstiloMac.conservarColores(boton, encima: e.transparente, pulsado: e.transparente)
            ToolTipService.setToolTip(boton, ayuda)
            AutomationProperties.setName(boton, texto)
            boton.click.addHandler { _, _ in accion() }
            etiquetas.children.append(boton)
        }
        if let info = versionNueva {
            poner(L("⬆ Versión \(info.version) disponible"), e.tema.good,
                  ayuda: L("Hay una versión nueva de Terminal NetDeck: clic para verla")) { [weak self] in
                self?.offerUpdate(info)
            }
        }
        if multiActivo { etiquetas.children.append(e.etiqueta(L("MULTIEXEC ×\(destinosMulti)"), e.tema.warning)) }
        for ref in MainActor.assumeIsolated({ credenciales.blocked }) {
            poner(L("🔒 «\(ref.account)» · Desbloquear"), e.tema.warning,
                  ayuda: L("Un equipo la ha rechazado: no se escribe sola durante 15 min. Clic para que vuelva a escribirse sola.")) { [weak self] in
                MainActor.assumeIsolated { self?.desbloquear(ref) }
            }
        }
        let equipos: String
        switch settings.modoClaveEquipo {
        case .autoType: equipos = L("AUTO")
        case .suggest: equipos = L("SUGERIR")
        case .off: equipos = L("NO")
        }
        etiquetas.children.append(e.etiqueta(L("🔑 SESIÓN \(settings.contrasenaAutomatica ? "AUTO" : "MANUAL") · EQUIPOS \(equipos)"),
                                             e.tema.accent2))
    }

    // MARK: - barra lateral

    /// La portada cuando no hay ninguna pestaña en esta ventana, como en el Mac.
    private func actualizarPortada() {
        portada.view.visibility = selected == nil ? .visible : .collapsed
        guard selected == nil else { return }
        let e = estilo
        var reabrir: (titulo: String, accion: () -> Void)?
        if let entrada = entradaReabrir() {
            let cuantas = quedaron.tabs.count, ventanas = quedaron.windows.count
            let inicio = ventanas > 1 ? L("Reabrir las \(cuantas) de la última vez, en \(ventanas) ventanas: ")
                                      : L("Reabrir las \(cuantas) de la última vez: ")
            reabrir = (inicio + entrada.ayuda, entrada.accion)
        }
        portada.pintar(estilo: e, sesiones: MainActor.assumeIsolated { sessions.profiles }, favoritas: favoritas,
                       crt: settings.efectoCRT && !contrasteActivo, reabrir: reabrir,
                       icono: { [weak self] in self?.iconoTransporte($0) ?? ("", e.texto) })
    }

    func buildSidebar() {
        defer { actualizarPortada() }
        let filter = buscarSesion.caja.text.trimmingCharacters(in: .whitespaces)
        let ordenFavoritas = ordenFavoritas
        favoritas = Set(ordenFavoritas)
        recientes = SessionLists.recents((try? SafeFile.read(recientesURL)) ?? "")

        sidebar.children.clear()
        botonesSesion.removeAll()
        actualizarOrigenSesiones()

        let grupos = MainActor.assumeIsolated { sessions.groups }
        let todosPerfiles = grupos.flatMap { $0.1 }

        if filter.isEmpty {
            let perfilesFavoritas = ordenFavoritas.compactMap { nombre in todosPerfiles.first { $0.name == nombre } }
            let perfilesRecientes = recientes.filter { !favoritas.contains($0) }.prefix(5)
                .compactMap { nombre in todosPerfiles.first { $0.name == nombre } }
            let secciones = [(Glifo.estrella, L("Favoritas"), estilo.aviso, perfilesFavoritas),
                             (Glifo.recientes, L("Recientes"), estilo.acento2, perfilesRecientes)]
            for (index, seccion) in secciones.enumerated() where !seccion.3.isEmpty {
                let clave = Self.clavesSeccionesLaterales[index]
                sidebar.children.append(makeSidebarSeccion(seccion.0, seccion.1, seccion.2, seccion.3.count, clave: clave))
                if !plegados.contains(clave) {
                    for perfil in seccion.3 { sidebar.children.append(makeSidebarRow(perfil)) }
                }
            }
            if !perfilesFavoritas.isEmpty || !perfilesRecientes.isEmpty {
                let separador = Border()
                separador.height = 1
                separador.margin = Thickness(left: 4, top: 6, right: 4, bottom: 6)
                separador.background = estilo.panel
                sidebar.children.append(separador)
            }
        }

        let arbol = grupos.map { grupo in
            (name: grupo.name, items: grupo.profiles.filter { $0.matches(filter) })
        }.filter { !$0.items.isEmpty }
        if arbol.isEmpty, !filter.isEmpty {
            let mensaje = EstiloMac.letra(L("Nada coincide con «\(filter)»"), tamano: 11, color: estilo.apagado)
            mensaje.margin = Thickness(left: 8, top: 8, right: 8, bottom: 0)
            sidebar.children.append(mensaje)
        }
        let todas = grupos.map { (name: $0.name, items: $0.profiles) }
        for fila in GroupTree.rows(arbol, collapsed: filter.isEmpty ? plegados : []) {
            switch fila {
            case .folder(let path, let nombre, let depth, let cantidad):
                let perfiles = GroupTree.items(under: path, in: todas)
                sidebar.children.append(makeSidebarGrupoHeader(path, nombre: nombre, profundidad: depth, cuenta: cantidad,
                                                               perfiles: perfiles, buscando: !filter.isEmpty))
            case .item(let perfil, let depth):
                sidebar.children.append(makeSidebarRow(perfil, profundidad: max(0, depth - 1)))
            }
        }
    }

    private func actualizarOrigenSesiones() {
        origenSesiones.text = MainActor.assumeIsolated {
            sessions.source.map { AppPaths.tilde($0.path) }
                ?? (sessions.profiles.isEmpty ? L("sin sesiones todavía") : L("sesiones de ejemplo"))
        }
        ToolTipService.setToolTip(origenSesiones, origenSesiones.text)
    }

    private func plegarGrupo(_ clave: String) {
        var actual = plegados
        if actual.contains(clave) { actual.remove(clave) } else { actual.insert(clave) }
        plegados = actual
        buildSidebar()
    }

    private func makeSidebarSeccion(_ glifo: String, _ titulo: String, _ color: SolidColorBrush, _ cuenta: Int,
                                     clave: String) -> Button {
        let boton = filaCarpeta(glifo, titulo, color, cuenta: cuenta, profundidad: 0, plegada: plegados.contains(clave))
        boton.click.addHandler { [weak self] _, _ in self?.plegarGrupo(clave) }
        return boton
    }

    private func makeSidebarGrupoHeader(_ grupo: String, nombre visible: String, profundidad: Int, cuenta: Int,
                                        perfiles: [SessionProfile], buscando: Bool) -> Button {
        let plegado = !buscando && plegados.contains(grupo)
        let boton = filaCarpeta(plegado ? Glifo.carpeta : Glifo.carpetaAbierta, L(nombre: visible), estilo.acento2,
                                cuenta: cuenta, profundidad: profundidad, plegada: plegado)
        AutomationProperties.setAutomationId(boton, "Grupo_\(grupo)")
        boton.contextFlyout = menu { $0.opcionesGrupo(grupo, perfiles) }
        boton.click.addHandler { [weak self] _, _ in
            guard let self, !buscando else { return }
            self.plegarGrupo(grupo)
        }
        return boton
    }

    /// `FolderRow` del Mac, con sus medidas: la flecha, el icono, el nombre y cuántas lleva.
    private func filaCarpeta(_ glifo: String, _ titulo: String, _ color: SolidColorBrush, cuenta: Int, profundidad: Int,
                             plegada: Bool) -> Button {
        let e = estilo
        let fila = filaLateral(columnas: [.auto, .auto, .star, .auto])
        let flecha = EstiloMac.icono(plegada ? Glifo.flechaDerecha : Glifo.flechaAbajo, tamano: 8, color: e.apagado)
        flecha.width = 10
        let icono = EstiloMac.icono(glifo, tamano: 12, color: color)
        icono.width = 16
        icono.margin = Thickness(left: 5, top: 0, right: 5, bottom: 0)
        let nombre = EstiloMac.letra(titulo, tamano: 12, peso: 600, color: e.texto)
        nombre.textTrimming = .characterEllipsis
        colocar([flecha, icono, nombre, EstiloMac.letra("\(cuenta)", tamano: 10, color: e.apagado)], en: fila)
        let boton = Button()
        e.plano(boton)
        boton.content = fila
        boton.minHeight = 0
        boton.height = 24
        boton.padding = Thickness(left: 4 + 14 * Double(profundidad), top: 0, right: 8, bottom: 0)
        boton.pointerEntered.addHandler { _, _ in flecha.foreground = e.acento }
        boton.pointerExited.addHandler { _, _ in flecha.foreground = e.apagado }
        AutomationProperties.setName(boton, titulo)
        AutomationProperties.setHelpText(boton, plegada ? L("plegado, \(cuenta) sesiones") : L("desplegado, \(cuenta) sesiones"))
        return boton
    }

    /// Columnas de una fila de la barra lateral; `.pixel` es la del icono (22).
    private func filaLateral(columnas: [GridUnitType]) -> Grid {
        let fila = Grid()
        for tipo in columnas {
            let columna = ColumnDefinition()
            columna.width = GridLength(value: tipo == .pixel ? 22 : 1, gridUnitType: tipo)
            fila.columnDefinitions.append(columna)
        }
        return fila
    }

    /// «Distinguir sin color»: Windows no tiene ese ajuste; vale con contraste alto o con los filtros de color.
    private var formasSinColor: Bool {
        var activo = DWORD(0), bytes = DWORD(MemoryLayout<DWORD>.size)
        let leido = "Software\\Microsoft\\ColorFiltering".withCString(encodedAs: UTF16.self) { clave in
            "Active".withCString(encodedAs: UTF16.self) { valor in
                RegGetValueW(HKEY_CURRENT_USER, clave, valor, DWORD(0x10 /* RRF_RT_REG_DWORD */), nil, &activo, &bytes)
            }
        }
        return contrasteActivo || (Int(leido) == Int(ERROR_SUCCESS) && activo != 0)
    }

    /// Las formas de `TabStatus.symbol` del Mac.
    private static func forma(_ estado: TabStatus) -> String {
        switch estado {
        case .connected: "\u{25CF}"
        case .connecting: "\u{25CC}"
        case .needsPassword: "!"
        case .failed, .closed: "\u{2715}"
        }
    }

    private func colocar(_ elementos: [FrameworkElement], en fila: Grid) {
        for (indice, elemento) in elementos.enumerated() {
            Grid.setColumn(elemento, Int32(indice))
            fila.children.append(elemento)
        }
    }

    /// Icono y color de cada tipo de sesión, como en el Mac (ssh acento2, telnet aviso, sftp/ftp bien, serie acento).
    func iconoTransporte(_ perfil: SessionProfile) -> (String, SolidColorBrush) {
        let e = estilo
        switch perfil.transport {
        case .ssh: return (perfil.proxyJump.isEmpty ? Glifo.terminal : Glifo.salto, e.acento2)
        case .telnet: return (Glifo.red, e.aviso)
        case .sftp: return (Glifo.carpeta, e.bien)
        case .ftp: return (Glifo.disco, e.bien)
        case .serial: return (Glifo.serie, e.acento)
        case .local: return (Glifo.terminal, e.texto)
        }
    }

    private func subtitulo(_ perfil: SessionProfile) -> String {
        switch perfil.transport {
        case .serial: return perfil.serial?.device ?? L("Serie")
        case .local: return L("Este equipo")
        default: return perfil.endpoint.description
        }
    }

    private func makeSidebarRow(_ perfil: SessionProfile, profundidad: Int = 0) -> Grid {
        let e = estilo
        let elegido = (sesionLateral ?? selected?.route.sessionName) == perfil.name
        let (glifo, tono) = iconoTransporte(perfil)
        let fila = filaLateral(columnas: [.pixel, .auto, .star, .auto])
        let icono = EstiloMac.icono(glifo, tamano: 11, color: elegido ? e.acento : tono)
        icono.width = 16
        icono.horizontalAlignment = .left
        let nombre = EstiloMac.letra(perfil.displayName, tamano: 12, peso: 500, color: e.texto)
        let detalle = EstiloMac.letra(subtitulo(perfil), tamano: 10, color: e.apagado)
        detalle.margin = Thickness(left: 6, top: 1, right: 4, bottom: 0)
        let marcas = StackPanel()
        marcas.orientation = .horizontal
        marcas.spacing = 6
        marcas.verticalAlignment = .center
        if settings.sesionInicio == perfil.name {
            let inicio = EstiloMac.icono(Glifo.encendido, tamano: 9, color: e.aviso)
            ToolTipService.setToolTip(inicio, L("Se abre al arrancar (Ctrl+Alt+K)"))
            marcas.children.append(inicio)
        }
        let punto = EstiloMac.letra("\u{25CF}", tamano: 8, color: e.bien)
        AutomationProperties.setName(punto, L("Sesi\u{00F3}n abierta"))
        punto.visibility = abierta(perfil.name) ? .visible : .collapsed
        marcas.children.append(punto)
        if favoritas.contains(perfil.name) {
            marcas.children.append(EstiloMac.icono(Glifo.estrella, tamano: 9, color: e.aviso))
        }
        colocar([icono, nombre, detalle, marcas], en: fila)

        let btn = Button()
        e.plano(btn)
        btn.content = fila
        btn.minHeight = 0
        btn.height = 24
        btn.padding = Thickness(left: 19 + 14 * Double(profundidad), top: 0, right: 8, bottom: 0)
        if !elegido {
            btn.pointerEntered.addHandler { _, _ in icono.foreground = e.acento }
            btn.pointerExited.addHandler { _, _ in icono.foreground = tono }
        }
        // (la elegida, como el Mac: el acento al 20 % y la barra de 2 px a la izquierda con su halo)
        let (vista, barra) = e.conBarra(btn)
        if elegido { btn.background = e.acento(alfa: 0.2) }
        barra.visibility = elegido ? .visible : .collapsed
        ToolTipService.setToolTip(btn, "\(perfil.displayName) \u{00B7} \(subtitulo(perfil))")
        AutomationProperties.setAutomationId(btn, "Sesion_\(perfil.name)")
        AutomationProperties.setName(btn, perfil.displayName)
        botonesSesion.append((perfil.name, btn, barra, punto))
        // Un clic conecta (el asistente dice «haz clic en el equipo»); el clic derecho abre el menú y no llega aquí.
        btn.click.addHandler { [weak self] _, _ in
            guard let self, !esSegundoClic() else { return }
            seleccionarFilaSesion(perfil.name)
            openProfile(perfil)
            ultimoClicSesion?.cuando = GetTickCount64()          // (el segundo clic espera a que acabe de abrirse)
        }
        btn.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key.rawValue == 13 else { return }
            args.handled = true
            self?.openProfile(perfil)
        }
        btn.contextFlyout = menu { $0.opcionesSesion(perfil) }
        return vista
    }

    /// El segundo clic de un doble clic no abre otra pestaña ni vuelve a mandar la contraseña, caiga en la fila que caiga:
    /// al conectar, «Recientes» crece y mueve las filas bajo el ratón (el `clickCount` del Mac).
    private func esSegundoClic() -> Bool {
        var punto = POINT()
        guard GetCursorPos(&punto) else { return false }
        let ahora = GetTickCount64(), ultimo = ultimoClicSesion
        ultimoClicSesion = (punto, ahora)
        guard let ultimo else { return false }
        return ahora &- ultimo.cuando < UInt64(GetDoubleClickTime())
            && abs(punto.x - ultimo.punto.x) <= GetSystemMetrics(SM_CXDOUBLECLK)
            && abs(punto.y - ultimo.punto.y) <= GetSystemMetrics(SM_CYDOUBLECLK)
    }

    /// Alguna de sus pestañas sigue conectada (el punto verde de la fila).
    private func abierta(_ sesion: String) -> Bool {
        terminals.contains { !$0.closed && $0.route.sessionName == sesion }
    }

    private func seleccionarFilaSesion(_ nombre: String) {
        sesionLateral = nombre
        for (sesion, boton, barra, _) in botonesSesion {
            let activa = sesion == nombre
            boton.background = activa ? estilo.acento(alfa: 0.2) : estilo.transparente
            barra.visibility = activa ? .visible : .collapsed
        }
    }

    func alternarFavorita(_ nombre: String) {
        do {
            var orden = try SessionLists.loadFavorites(favoritasURL)
            if orden.contains(nombre) { orden.removeAll { $0 == nombre } } else { orden.append(nombre) }
            try SessionLists.saveFavorites(orden, to: favoritasURL)
            buildSidebar()
        } catch {
            estado = error.localizedDescription
        }
    }

    // MARK: - gestor de sesiones

    /// El gestor del Mac, en una sesión, con una nueva o en el importador; si ya estaba abierto con cambios, pregunta antes.
    func showGestorSesiones(_ foco: SessionDraft.Focus? = nil) {
        estado = ""
        MainActor.assumeIsolated {
            credenciales.refresh()
            if gestor.mostrar(foco) { showPanel(gestor.view) }
        }
    }

    func newSession(grupo: String? = nil, kind: SessionProfile.Transport = .ssh) {
        showGestorSesiones(.new(group: grupo == "Sin grupo" ? nil : grupo, kind: kind))
    }

    func editSession(_ perfil: SessionProfile) { showGestorSesiones(.session(perfil.name)) }

    func duplicateProfile(_ perfil: SessionProfile) { showGestorSesiones(.duplicate(perfil.name)) }

    // MARK: - acciones de pestaña (como el menú de la pestaña del Mac)

    /// Otra conexión en la misma pestaña, con lo que diga ahora su sesión guardada.
    func reconectar(_ tab: PestanaTerminal) {
        guard !tab.cerrada, !esperaAlRenombrado() else { return }
        auto { $0.sharedGate.abortAll() }
        DebugLog.log("pestaña", "«\(titulo(tab))» reconectar")
        tab.avisoClave = nil
        if let perfil = MainActor.assumeIsolated({ tab.route.sessionName.flatMap { sessions.profile(named: $0)?.terminal } }) {
            tab.perfil = perfil
            aplicarPerfil(tab)
        }
        if tab.explorador != nil, !tab.consola { reconectarExplorador(tab) } else { tab.reconectar() }
    }

    func cerrarPestana(_ tab: PestanaTerminal) {
        if let suelta = ventanasPestana[ObjectIdentifier(tab)] { try? suelta.window.close(); return }
        guard terminals.contains(where: { $0 === tab }) else { return }
        DebugLog.log("pestaña", "«\(titulo(tab))» cerrada")
        let grababa = auto { $0.recording } == tab.id
        tab.close()
        removeFromMain(tab)
        if grababa { auto { $0.stopRecording() } }
    }

    func renombrarPestana(_ tab: PestanaTerminal) {
        Task { @MainActor [weak self, weak tab] in
            guard let self, let tab,
                  let nombre = await Pregunta.principal.pedir(L("Nombre de la pestaña (se queda hasta que entres en otro equipo)"),
                                                              valor: titulo(tab), id: "RenombrarPestana") else { return }
            tab.place.rename(nombre)
        }
    }

    func titulo(_ tab: PestanaTerminal) -> String { tab.place.title(tab.route) }

    /// Ctrl+= / Ctrl+- / Ctrl+0: la letra del terminal más grande, más pequeña o la de siempre.
    func zoomLetra(_ paso: Int?) {
        // (Ctrl+0: vuelve a «Automático: el del tema», como ⌘0 en el Mac)
        var nuevo = settings
        if let paso {
            nuevo.tamanoAuto = false
            nuevo.tamano = min(AjustesTerminal.tamanos.upperBound, max(AjustesTerminal.tamanos.lowerBound, settings.tamano + paso))
        } else {
            nuevo.tamanoAuto = true
            nuevo = nuevo.conTamanoDelTema()
        }
        guard nuevo != settings else { return }
        saveAjustes(nuevo)
        estado = L("Letra: \(nuevo.tamano) pt")
    }

    func irAPestana(_ numero: Int) {
        if let i = TabShortcut.index(numero, count: terminals.count) { select(terminals[i]) }
    }

    func confirmDeleteProfile(_ perfil: SessionProfile) {
        Task { @MainActor [weak self] in
            // (si el archivo no se puede leer, no se sigue: guardar uno vacío borraría todas las sesiones)
            guard await Pregunta.principal.confirmar(L("¿Borrar la sesión «\(perfil.name)»?"),
                                                     L("Queda una copia en ssh_config.anterior. Su contraseña del Llavero no se toca."),
                                                     ok: L("Borrar"), destructivo: true, id: "BorrarSesion"),
                  let self, var archivo = archivoEditable() else { return }
            archivo.sessions.removeAll { $0.name == perfil.name }
            guard persistirSesiones(archivo) else { return }
            if favoritas.contains(perfil.name) { alternarFavorita(perfil.name) }
        }
    }

    /// Abre el Explorador con el ssh_config de las sesiones marcado: se ve aunque su carpeta (`.config`) esté oculta, sin
    /// tener que activar «Elementos ocultos». Si aún no existe, la carpeta donde se creará.
    func mostrarArchivoSesiones() {
        guard !isDemo else {
            estado = L("En la demo las sesiones están sólo en memoria: no hay archivo")
            return
        }
        let archivo = SessionFile.defaultURL
        if FileManager.default.fileExists(atPath: archivo.path) {
            ArchivosExplorador.mostrarEnExplorador(archivo)
        } else {
            let carpeta = archivo.deletingLastPathComponent()
            AppPaths.ensure(carpeta)
            ArchivosExplorador.mostrarEnExplorador(carpeta)
        }
    }

    func recargarSesiones() {
        guard !isDemo else { return }
        if FileManager.default.fileExists(atPath: SessionFile.defaultURL.path) {
            MainActor.assumeIsolated { sessions.load(from: SessionFile.defaultURL) }
        } else {
            MainActor.assumeIsolated { sessions.load() }
        }
        buildSidebar()
        estado = L("Sesiones recargadas")
    }

    /// Una hoja encima de la ventana, nunca varias a la vez; nil, ninguna.
    func showPanel(_ panel: ScrollViewer?) {
        MainActor.assumeIsolated {
            if tarjeta.vista === ajustes.view, panel !== ajustes.view { ajustes.vaciar() }
        }
        tarjeta.mostrar(panel)
        if panel == nil { focusTerminal() }
    }

    /// Lo que va encima de una hoja sin cerrarla (una contraseña, un color, los huecos); nil lo quita y sigue la de debajo.
    func mostrarSubhoja(_ vista: ScrollViewer?) {
        subhoja.mostrar(vista)
        guard vista == nil else { return }
        if tarjeta.abierta { tarjeta.recuperarFoco() } else { focusTerminal() }
    }

    func recuperarFocoSubhoja() { subhoja.recuperarFoco() }

    // MARK: - pegado seguro y MultiExec

    /// Texto del portapapeles (Win32: el WinRT es asincrono y no merece la pena aqui).
    func pasteboardText() -> String? {
        guard OpenClipboard(nil) else { return nil }
        defer { CloseClipboard() }
        guard let handle = GetClipboardData(UINT(CF_UNICODETEXT)), let pointer = GlobalLock(handle) else { return nil }
        defer { GlobalUnlock(handle) }
        return String(decodingCString: pointer.assumingMemoryBound(to: UInt16.self), as: UTF16.self)
    }

    // MARK: - MultiExec en vivo

    func multiExec() {
        multiActivo.toggle()
        construirBarraBotones()        // (la ayuda de cada botón dice si va a todas)
        actualizarMultiExec()
        construirPestanas()
        focusTerminal()
    }

    func actualizarMultiExec() {
        for pintar in pintoresPanel { pintar() }
        auto { $0.syncMultiExec() }
        destinosMulti = enMulti.count
        actualizarIconosActivos()
        refrescarEtiquetas()
    }

    // MARK: - listas de equipos

    func mostrarListas() {
        MainActor.assumeIsolated {
            credenciales.refresh()
            listas.mostrar()
            showPanel(listas.view)
        }
    }

    func leerListas() throws -> ListLibrary { isDemo ? listasDemo : try ListLibrary(contentsOf: ListLibrary.defaultURL) }

    func guardarListas(_ archivo: ListLibrary) throws {
        if isDemo { listasDemo = archivo } else { try archivo.save() }
    }

    // MARK: - botones de órdenes

    /// botones.txt como está en el disco; si no se puede leer, los que ya tenía la barra (y el motivo, en la de estado).
    func leerBotones() -> ButtonFile {
        if isDemo { return archivoBotones }
        do {
            return try SafeFile.read(ButtonFile.defaultURL).map { ButtonFile(text: $0) } ?? ButtonFile()
        } catch {
            estado = "\u{2717} " + error.localizedDescription
            return archivoBotones
        }
    }

    /// Lo del disco, también en la barra (`reloadButtons` del Mac).
    @discardableResult
    func recargarBotones() -> ButtonFile {
        archivoBotones = leerBotones()
        construirBarraBotones()
        return archivoBotones
    }

    /// botones.txt entero (SafeFile, copia .anterior) y la barra con lo nuevo; el motivo, si no se ha podido.
    func guardarBotones(_ file: ButtonFile) -> String? {
        do {
            if !isDemo { try file.save() }
            archivoBotones = file
            construirBarraBotones()
            return nil
        } catch {
            ErrorLog.error("botones", "guardar: \(error.localizedDescription)")
            return error.localizedDescription
        }
    }

    // MARK: - macros

    func showMacros() {
        panelMacros.show()
        showPanel(panelMacros.view)
    }

    /// El motivo, si no se han podido guardar.
    private func guardarMacros(_ nuevas: MacroLibrary) -> String? {
        guard !isDemo else { macrosDemo = nuevas; return nil }
        do {
            try nuevas.save(setAsideUnusable: MacroLibrary.load().error != nil)
            return nil
        } catch {
            ErrorLog.error("macros", "no se han podido guardar: \(error.localizedDescription)")
            return error.localizedDescription
        }
    }

    // MARK: - espacios e historial

    func showTerminalSearch() {
        guard let selected else { return }
        let barra = selected.barraBuscar ?? BarraBuscarTerminal(selected)
        selected.barraBuscar = barra
        estado = ""
        showPanel(nil)
        barra.abrir(en: vistas[panelActivo])
    }

    // MARK: - actualizaciones

    /// Lleva `body` al hilo de WinUI (las tareas de la red acaban en otro).
    func onUI(_ body: @escaping (NetDeckWindows) -> Void) {
        _ = try? window?.dispatcherQueue?.tryEnqueue { [weak self] in
            if let self { body(self) }
        }
    }

    /// Al arrancar (si ha pasado un día desde la última consulta) y luego una vez al día mientras siga abierta, como el
    /// `UpdateChecker` del Mac. En silencio: una versión nueva sólo enciende su etiqueta en la barra de estado.
    private func vigilarActualizaciones() {
        guard !isDemo else { return }
        Task { @MainActor [weak self] in
            let defaults = AppDefaults.shared, clave = "lastUpdateCheck"
            while let self {
                if settings.buscarActualizaciones, UpdateCheck.isDue(last: defaults.object(forKey: clave) as? Date) {
                    do {
                        versionNueva = try await UpdateChecker.shared.check(portable: PortableUpdate.appFolder() != nil)
                        // (sólo si ha contestado: sin red se reintenta en la próxima vuelta)
                        defaults.set(Date(), forKey: clave)
                        refrescarEtiquetas()
                    } catch {
                        ErrorLog.warning("actualizaciones", "sin respuesta: \(error.localizedDescription)")
                    }
                }
                try? await Task.sleep(for: .seconds(60 * 60))
            }
        }
    }

    /// La última versión, a mano (`checkForUpdates` del Mac): si hay una más nueva, se ofrece.
    func checkUpdates() {
        // (solo para probar la interfaz: NETDECK_UPDATE_FAKE=1 en la demo enseña una actualizacion inventada, sin red)
        if isDemo, ProcessInfo.processInfo.environment["NETDECK_UPDATE_FAKE"] == "1",
           let url = URL(string: "https://github.com/Iljonis/Terminal-NetDeck/releases/download/v9.9.9/Terminal-NetDeck-9.9.9.msi") {
            offerUpdate(UpdateInfo(version: "9.9.9", downloadURL: url, sha256: String(repeating: "0", count: 64)))
            return
        }
        estado = L("⬆ Buscando actualizaciones…")
        Task { @MainActor [weak self] in
            do {
                let nueva = try await UpdateChecker.shared.check(portable: PortableUpdate.appFolder() != nil)
                guard let self else { return }
                guard let nueva else { estado = L("⬆ Estás al día (\(UpdateChecker.currentVersion))"); return }
                estado = L("⬆ Hay una versión nueva: \(nueva.version)")
                offerUpdate(nueva)
            } catch {
                ErrorLog.warning("actualizaciones", "no se ha podido comprobar: \(error.localizedDescription)")
                self?.estado = L("✗ No se ha podido comprobar: \(error.localizedDescription)")
            }
        }
    }

    /// El aviso del Mac, con lo que añade Windows: al instalador hay que darle permiso de administrador.
    private func offerUpdate(_ info: UpdateInfo) {
        versionNueva = info
        refrescarEtiquetas()
        let texto = L("Tienes la \(UpdateChecker.currentVersion). ") + L("Se descarga de GitHub, se comprueba y se vuelve a abrir con tus pestañas. ")
            + (info.portable ? "" : L("Windows te pedirá permiso de administrador. ")) + L("Tus sesiones, ajustes y el Llavero se conservan.")
        Task { @MainActor [weak self] in
            let r = await Pregunta.principal.run(L("Terminal NetDeck \(info.version) disponible"), texto,
                                                 botones: [L("Actualizar ahora"), L("Ver qué cambia"), L("Más tarde")], id: "Actualizacion")
            if r.boton == 0 { self?.installUpdate() }
            if r.boton == 1, let pagina = info.page { self?.abrirRuta(pagina) }
        }
    }

    /// `Updater.install` del Mac: baja la versión nueva, la comprueba y la pone, con la app cerrada, el instalador (o, en la
    /// portable, `PortableUpdate`), que la vuelve a abrir.
    private func installUpdate() {
        guard let info = versionNueva else { return }
        showPanel(nil)
        // (cada ventana es otra copia de la app: con una abierta, los archivos que hay que sustituir están en uso)
        guard !VentanaWin32.hayOtraVentana() else {
            estado = L("✗ Cierra las otras ventanas de Terminal NetDeck y vuelve a pulsar «Actualizar ahora»")
            return
        }
        estado = L("⬆ Descargando la \(info.version)…")
        Task { [weak self] in
            do {
                let archivo = try await UpdateChecker.shared.downloadAndVerify(info)
                let nueva = info.portable ? try PortableUpdate.prepare(zip: archivo) : archivo
                guard let exe = PortableUpdate.executable() else { throw UpdateFailure(L("ruta no válida")) }
                // (sesiones y demás: si no se pueden copiar, no se actualiza)
                try DataBackup.standard.snapshotBeforeInstall(reason: "actualizar-\(info.version)")
                if info.portable {
                    guard try PortableUpdate.launchReplacement(new: nueva, app: exe.deletingLastPathComponent()) else {
                        throw UpdateFailure(L("no se ha podido lanzar la sustitución"))
                    }
                } else {
                    try UpdateChecker.shared.launchInstaller(at: nueva, reopening: exe)
                }
                DebugLog.log("actualizaciones", "instalando la \(info.version)")
                // (lo que la sustituye espera a que este proceso termine: se cierra todo como al cerrar la ventana)
                self?.onUI { app in
                    AppDefaults.shared.set(info.version, forKey: Self.claveActualizando)
                    app.cerrandoSinPreguntar = true
                    app.pestanasGuardadas.requestReopen()
                    app.despedirVentana()
                    app.cerrarSueltas()
                    try? app.window?.close()
                }
            } catch {
                let motivo = error.localizedDescription
                ErrorLog.error("actualizaciones", "no se ha podido instalar la \(info.version): \(motivo)")
                self?.onUI { $0.estado = L("✗ No se ha podido actualizar: \(motivo)") }
            }
        }
    }

    private static let claveActualizando = "actualizandoA"

    /// Se cerró para actualizarse y sigue siendo la de antes (se negó el permiso de administrador, falló el instalador): lo dice.
    private func avisarSiNoSeActualizo() {
        guard let version = AppDefaults.shared.string(forKey: Self.claveActualizando) else { return }
        AppDefaults.shared.removeObject(forKey: Self.claveActualizando)
        if UpdateCheck.isNewer(version, than: UpdateChecker.currentVersion) {
            estado = L("✗ La \(version) no se ha instalado: sigues con la \(UpdateChecker.currentVersion)")
        }
    }

    // MARK: - cerrar con conexiones abiertas

    /// El botón de cerrar la ventana: con pestañas en marcha, se pregunta antes (`CloseGuard`, como el Mac). Cerrar la
    /// principal se lleva las pestañas sueltas, que sin ella no tienen adónde volver.
    private func vigilarCierre() {
        window?.appWindow?.closing.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            args.cancel = !self.permitirCierre()
        }
    }

    /// Con la ventana ya creada: el cierre pasa por `permitirCierre` aunque `AppWindow.Closing` no avise.
    private func vigilarCierreWin32() {
        guard let principal = VentanaWin32.principal() else { return }
        VentanaWin32.vigilarCierre(principal) { [weak self] in self?.permitirCierre() ?? true }
    }

    /// true: se cierra; false: se pregunta antes y sólo se cierra si se confirma.
    private func permitirCierre() -> Bool {
        guard !cerrandoSinPreguntar else { return true }
        let vivas = terminals.filter { !$0.closed }.count + ventanasPestana.values.filter { !$0.session.closed }.count
        guard let pregunta = CloseGuard.closingWindow(live: vivas, isLast: !VentanaWin32.hayOtraVentana()) else {
            despedirVentana()
            cerrarSueltas()
            return true
        }
        preguntarCierre(pregunta)
        return false
    }

    private func preguntarCierre(_ pregunta: CloseGuard.Question) {
        Pregunta.principal.abandonar()
        Task { @MainActor [weak self] in
            guard await Pregunta.principal.confirmar(pregunta.title, pregunta.message, ok: pregunta.confirm, destructivo: true,
                                                     id: "CerrarVentana"), let self else { return }
            cerrandoSinPreguntar = true
            despedirVentana()
            cerrarSueltas()
            try? window?.close()
        }
    }

    private func cerrarSueltas() {
        for suelta in Array(ventanasPestana.values) { try? suelta.window.close() }
    }

    /// La ventana de una pestaña suelta pregunta lo mismo, en ella.
    private func vigilarCierreSuelta(_ window: Window, _ id: ObjectIdentifier) {
        let puedeCerrar: () -> Bool = { [weak self] in
            // (devuelta a la principal: se cierra vacía)
            guard let self, !cerrandoSinPreguntar, cierresConfirmados.remove(id) == nil, let suelta = ventanasPestana[id],
                  let pregunta = CloseGuard.closingWindow(live: suelta.session.closed ? 0 : 1, isLast: false) else { return true }
            suelta.pregunta.abandonar()
            Task { @MainActor [weak self] in
                guard await suelta.pregunta.confirmar(pregunta.title, pregunta.message, ok: pregunta.confirm, destructivo: true,
                                                      id: "CerrarSuelta") else { return }
                self?.cierresConfirmados.insert(id)
                try? suelta.window.close()
            }
            return false
        }
        window.appWindow?.closing.addHandler { _, args in args?.cancel = !puedeCerrar() }
        guardiaSuelta[id] = puedeCerrar
    }

    // MARK: - reabrir las de la última vez y recordar la posición

    /// Al arrancar: lo que quedó de la última vez y dónde poner la ventana. Devuelve si hay que maximizarla.
    private func prepararReapertura() -> Bool {
        // (se queda marcada mientras viva el proceso: así las demás copias saben que estas pestañas no están libres)
        _ = VentanaWin32.marcar(idVentana)
        // (la demo sólo guarda en su carpeta temporal, nunca en la tuya)
        guardando = !isDemo || !(ProcessInfo.processInfo.environment["NETDECK_HOME"] ?? "").isEmpty
        let guardado = pestanasGuardadas.read()
        if Self.ventanaPedida != nil {
            ventanaPropia = guardado.windows.first { $0.owner == idVentana }
        } else if !VentanaWin32.hayOtraVentana() {
            quedaron = guardado.closed(isAlive: VentanaWin32.sigueAbierta)
            actualizarPortada()
        }
        // (una segunda ventana no se pone encima de la primera)
        let donde: SavedPlacement?
        if let ventanaPropia {
            donde = ventanaPropia.frame.map { SavedPlacement(frame: $0, maximized: ventanaPropia.maximized == true) }
        } else {
            donde = VentanaWin32.hayOtraVentana() ? nil : SavedPlacement.read()
        }
        guard let donde else { return false }
        colocar(window, en: donde.frame)
        return donde.maximized
    }

    private func colocar(_ ventana: Window?, en marco: CGRect) {
        guard let app = ventana?.appWindow,
              let destino = WindowPlacement.restored(marco, screens: VentanaWin32.pantallas()) else { return }
        try? app.moveAndResize(RectInt32(x: Int32(destino.minX), y: Int32(destino.minY),
                                         width: Int32(destino.width), height: Int32(destino.height)))
    }

    /// abiertas.json al día: se llama cada vez que cambian las pestañas y al cerrar.
    private func guardarPestanas(forzar: Bool = false) {
        guard guardando else { return }
        var mias: [OpenWindows.Window] = []
        if !terminals.isEmpty {
            let donde = VentanaWin32.principal().flatMap(VentanaWin32.posicion)
            mias.append(OpenWindows.Window(tabs: terminals.map(\.route), frame: donde?.frame, owner: idVentana,
                                           maximized: donde?.maximized))
        }
        for suelta in ventanasPestana.values {
            var marco: CGRect?
            if let app = suelta.window.appWindow {
                let origen = app.position, tamano = app.size
                marco = CGRect(x: Int(origen.x), y: Int(origen.y), width: Int(tamano.width), height: Int(tamano.height))
            }
            mias.append(OpenWindows.Window(tabs: [suelta.session.route], frame: marco, owner: idVentana, detached: true))
        }
        guard forzar || mias != ultimoGuardado else { return }
        ultimoGuardado = mias
        pestanasGuardadas.update(owner: idVentana, with: mias, keepingClosed: !quedaron.isEmpty,
                                 isAlive: VentanaWin32.sigueAbierta)
    }

    /// Antes de cerrar la ventana principal: se guarda dónde estaba y con qué. Con otra ventana abierta, sus pestañas
    /// no se reabren (como al cerrar una ventana en el Mac); la última las deja para la próxima vez.
    private func despedirVentana() {
        guard guardando else { return }
        if let donde = VentanaWin32.principal().flatMap(VentanaWin32.posicion) { donde.write() }
        if VentanaWin32.hayOtraVentana() {
            pestanasGuardadas.update(owner: idVentana, with: [], keepingClosed: false, isAlive: VentanaWin32.sigueAbierta)
        } else {
            guardarPestanas(forzar: true)
        }
        guardando = false
    }

    /// «Reabrir las N de la última vez» del menú «+» (la portada del Mac).
    private func entradaReabrir() -> (texto: String, ayuda: String, accion: () -> Void)? {
        let rutas = quedaron.tabs
        guard !rutas.isEmpty else { return nil }
        return (L("Reabrir las \(rutas.count) de la última vez"),
                rutas.prefix(4).map(\.title).joined(separator: ", ") + (rutas.count > 4 ? "…" : ""),
                { [weak self] in self?.reabrir() })
    }

    /// Las de la primera ventana, aquí; las sueltas, sueltas; y cada una de las demás, en una ventana nueva.
    private func reabrir() {
        var resto = quedaron.windows
        DebugLog.log("app", "reabro \(quedaron.tabs.count) en \(resto.count) ventanas")
        quedaron = OpenWindows()
        if let i = resto.firstIndex(where: { $0.detached != true }) {
            let primera = resto.remove(at: i)
            if let marco = primera.frame { colocar(window, en: marco) }
            for ruta in primera.tabs { _ = open(ruta) }
            if primera.maximized == true, let principal = VentanaWin32.principal() { VentanaWin32.maximizar(principal) }
        }
        for ventana in resto {
            if ventana.detached == true, let ruta = ventana.tabs.first {
                guard let tab = open(ruta) else { continue }
                detach(tab)
                if let marco = ventana.frame { colocar(ventanasPestana[ObjectIdentifier(tab)]?.window, en: marco) }
            } else {
                abrirEnOtraVentana(ventana)
            }
        }
        construirPestanas()
    }

    private func abrirEnOtraVentana(_ ventana: OpenWindows.Window) {
        let id = UUID().uuidString
        var guardada = ventana
        guardada.owner = id
        // (marcada desde aquí hasta que la copia nueva arranca, para que nadie la dé por cerrada)
        _ = VentanaWin32.marcar(id)
        pestanasGuardadas.update(owner: id, with: [guardada], keepingClosed: false, isAlive: VentanaWin32.sigueAbierta)
        nuevaVentana(argumentos: "--ventana \(id)")
    }

    // MARK: - tuneles

    func showTuneles() {
        estado = ""
        tuneles.show()
        showPanel(tuneles.view)
    }

    /// Inicia un tunel guardado (solo desde un clic): ruta de su sesion o del equipo escrito, y ssh sin shell; la
    /// contraseña, si hace falta, por el askpass (en una ventana), como en el Mac.
    private func startTunnel(_ tunnel: Tunnel) {
        guard !esperaAlRenombrado() else { return }
        do {
            let route = try MainActor.assumeIsolated { try tunnel.route(using: sessions) }
            let arguments = try tunnel.arguments(route: route, sharing: nil, configFile: isDemo ? try configDemoSSH().path : nil)
            MainActor.assumeIsolated {
                let (environment, sesion) = entornoSinPestana(route, config: sessions.source?.path)
                tunnelManager.start(tunnel, executable: SystemTools.ssh, arguments: arguments, environment: environment,
                                    askpass: sesion.map { ($0, ledgerClaves) })
            }
        } catch {
            MainActor.assumeIsolated { tunnelManager.markFailed(tunnel.id, error.localizedDescription) }
        }
        tuneles.stateChanged()
    }

    private func stopTunnel(_ id: Tunnel.ID) {
        Task { [weak self] in
            await self?.tunnelManager.stop(id)
            _ = try? self?.window?.dispatcherQueue?.tryEnqueue { self?.tuneles.stateChanged() }
        }
    }

    /// Cambio de estado de un tunel: repinta la lista (en el hilo de WinUI) y avisa en el panel.
    private func tunnelChanged(_ id: Tunnel.ID, _ state: TunnelState) {
        _ = try? window?.dispatcherQueue?.tryEnqueue { [weak self] in
            guard let self else { return }
            let name = self.tuneles.library.tunnel(id)?.name ?? "?"
            switch state {
            case .active: self.estado = L("Túnel «\(name)» activo")
            case .failed(let why):
                ErrorLog.warning("tuneles", "«\(name)»: \(why)")
                self.estado = L("✗ Túnel «\(name)»: \(why)")
            case .starting, .stopped: break
            }
            self.tuneles.stateChanged()
            self.actualizarIconosActivos()
        }
    }

    // MARK: - atajos

    /// Los atajos del Mac reciben Mayús cuando Ctrl forma parte de la entrada de la consola.
    private func shortcut(_ key: Int32) -> Bool {
        guard !hayEmergente, !hayAsistente, GetKeyState(Int32(VK_CONTROL)) < 0 else { return false }
        if GetKeyState(Int32(VK_MENU)) < 0 {
            switch key {
            case 68:
                toggleSplit()
                return true
            case 69:
                showWorkspaces()
                return true
            case 77:
                showMacros()
                return true
            case 84:
                showTuneles()
                return true
            case 82 where GetKeyState(Int32(VK_SHIFT)) < 0:
                recargarSesiones()
                return true
            case 70 where GetKeyState(Int32(VK_SHIFT)) < 0:   // (⌘⇧F del Mac)
                showPanel(nil)
                showBuscarRegistros()
                return true
            case 70:
                var cambios = settings
                cambios.filtroActivo.toggle()
                saveAjustes(cambios)
                return true
            case 75:
                guard let perfil = MainActor.assumeIsolated({ sessions.profile(named: settings.sesionInicio) }) else { return false }
                openProfile(perfil)
                return true
            default: return false
            }
        }
        let shift = GetKeyState(Int32(VK_SHIFT)) < 0
        // (con el teclado en la barra de buscar, copiar, pegar, cortar, elegir todo y deshacer son de su campo)
        if !shift, selected?.barraBuscar?.conFoco == true, [65, 67, 86, 88, 90].contains(key) { return false }
        switch key {
        case 78 where shift:                    // (⌘N del Mac)
            nuevaVentana()
        case 87 where shift:
            showPanel(nil)
            closeSelected()
        case 9:
            cycleTab(shift ? -1 : 1)
        case 219 where shift:
            cycleTab(-1)
        case 221 where shift:
            cycleTab(1)
        case 66 where shift:
            if let selected, SFTPPanel.offers(selected.route) { alternarLateralSFTP(selected) }
            else { showAjustes("botones") }
        case 67 where shift || vistas[panelActivo].tieneSeleccion:
            if vistas[panelActivo].copiarSeleccion() { return true }
            return shift
        case 68 where shift:
            if let selected { open(selected.route, perfil: selected.perfil) }
        case 69 where shift:
            showGestorSesiones()
        case 70 where shift:
            showTerminalSearch()
        case 72 where shift:
            var cambios = settings
            cambios.resaltado.toggle()
            saveAjustes(cambios)
        case 76 where shift:
            mostrarListas()
        case 77 where shift:
            multiExec()
        case 84 where shift:
            showPanel(nil)
            open(.local())
        case 75 where shift:
            showHojaConexion()
        case 80 where shift:
            showAjustes("contrasenas")
        case 86 where shift:
            safePaste()
        case 188:
            showAjustes()
        case 190:
            cortarTodo()
        case 82 where shift:
            if let selected { reconectar(selected) }
        case 83 where shift:
            alternarLateral()
        case 49...57 where !shift:
            showPanel(nil)
            irAPestana(Int(key) - 48)
        case 187, 107:
            zoomLetra(1)
        case 189, 109:
            zoomLetra(-1)
        case 48, 96:
            zoomLetra(nil)
        default:
            return false
        }
        return true
    }

    /// En la vista dividida, por sus paneles; si no, por las pestañas.
    func cycleTab(_ step: Int) {
        let tabs = panelDividido ? terminalesVisibles.compactMap { $0 } : terminals
        guard tabs.count > 1, let index = tabs.firstIndex(where: { $0 === selected }) else { return }
        select(tabs[(index + step + tabs.count) % tabs.count])
    }

    // MARK: - registro de sesiones

    private func vincularRegistro(_ vista: VistaTerminal, tab: @escaping () -> PestanaTerminal?) {
        vista.abrirRegistro = { [weak self] in self?.abrirRuta($0) }
        vista.mostrarRegistro = { [weak self] in self?.abrirRuta($0.deletingLastPathComponent()) }
        vista.pararRegistro = { [weak self] in
            if let tab = tab(), tab.archivoRegistro != nil { self?.alternarRegistro(tab) }
        }
    }

    func abrirRuta(_ url: URL) {
        let ruta = Array((url.isFileURL ? url.path : url.absoluteString).utf16) + [0]
        let verbo = Array("open".utf16) + [0]
        _ = ruta.withUnsafeBufferPointer { ruta in
            verbo.withUnsafeBufferPointer { verbo in
                ShellExecuteW(GetActiveWindow(), verbo.baseAddress, ruta.baseAddress, nil, nil, SW_SHOWNORMAL)
            }
        }
    }

    private func empezarRegistro(_ tab: PestanaTerminal) {
        let carpeta = settings.urlRegistro
        do {
            try tab.empezarRegistro(en: carpeta, encolar: { [weak self] accion in
                self?.onUI { _ in accion() }
            }, alFallar: { [weak self, weak tab] motivo in
                guard let self, let tab else { return }
                estado = L("✗ Se ha dejado de grabar «\(tab.title)»: \(motivo)")
                actualizarRegistro(tab)
            })
        } catch {
            estado = L("✗ No se graba «\(tab.title)»: no se puede escribir en \(AppPaths.tilde(carpeta.path)) (\(error.localizedDescription))")
        }
    }

    func alternarRegistro(_ tab: PestanaTerminal) {
        if tab.archivoRegistro != nil { tab.pararRegistro() } else { empezarRegistro(tab) }
        actualizarRegistro(tab)
    }

    private func actualizarRegistro(_ tab: PestanaTerminal) {
        if let separada = ventanasPestana[ObjectIdentifier(tab)] { renderDetached(separada) }
        construirPestanas()
        render()
    }

    // MARK: - tema de colores del terminal

    /// Los colores del tema (de NetDeckCore) en la superficie del terminal, en su paleta y en el texto, por trozos de color.
    private func applyTerminalTheme(_ theme: Theme?) {
        temaGlobal = theme
        paleta = theme.map(PaletaTerminal.init(tema:))
        var contraste = HIGHCONTRASTW()
        contraste.cbSize = UINT(MemoryLayout<HIGHCONTRASTW>.size)
        contrasteActivo = SystemParametersInfoW(UINT(SPI_GETHIGHCONTRAST), contraste.cbSize, &contraste, 0)
            && contraste.dwFlags & DWORD(HCF_HIGHCONTRASTON) != 0
        screenLook = look(tema: theme, texto: paleta?.texto ?? paletaBase.texto)
        for tab in terminals { aplicarPerfil(tab) }
        for separada in ventanasPestana.values {
            aplicarPerfil(separada.session)
            styleDetached(separada)
            renderDetached(separada)
        }
        for vista in vistas { vista.invalidate() }
        render()
    }

    private func look(tema: Theme?, texto: RGB) -> ScreenLook? {
        let filtro = ScreenFilter.resolve(choice: settings.filtro, on: settings.filtroActivo,
                                          theme: tema?.screenFilter, calm: contrasteActivo)
        return filtro.look(intensity: settings.intensidad, text: texto)
    }

    private func aplicarPerfil(_ tab: PestanaTerminal) {
        let perfil = tab.perfil
        tab.temaPantalla = perfil.theme.isEmpty ? temaGlobal : (settings.temaPersonalizado(perfil.theme) ?? temaGlobal)
        tab.paletaPantalla = tab.temaPantalla.map(PaletaTerminal.init(tema:))
        tab.filtroPantalla = look(tema: tab.temaPantalla, texto: tab.paletaPantalla?.texto ?? paletaBase.texto)
        tab.apply(palette: tab.paletaPantalla ?? paletaBase)
        tab.aplicarHistorial(perfil.scrollback ?? settings.scrollback)
    }

    private func vestirTerminal(_ vista: VistaTerminal, _ tab: PestanaTerminal?) {
        let perfil = tab?.perfil ?? TerminalProfile()
        let tema = tab?.temaPantalla ?? temaGlobal
        let colores = tab?.paletaPantalla ?? paleta
        let fuente = perfil.fontFamily.isEmpty ? settings.fuenteTerminal(tema ?? estilo.tema) : perfil.fontFamily
        let tamano: Double
        if perfil.fontSize > 0 {
            tamano = perfil.fontSize
        } else if settings.tamanoAuto, let tema {
            tamano = min(Double(AjustesTerminal.tamanos.upperBound), max(Double(AjustesTerminal.tamanos.lowerBound), Double(tema.size - 1)))
        } else {
            tamano = Double(settings.tamano)
        }
        vista.aplicarFuente(fuente, tamano: tamano, interlineado: perfil.lineSpacing > 0 ? perfil.lineSpacing : settings.interlineado)
        vista.copiarAlSeleccionar = settings.copiarAlSeleccionar
        vista.separadores = settings.separadores
        vista.filtro.apply(tab == nil ? screenLook : tab?.filtroPantalla)
        vista.surface.background = colores.map { brush($0.fondo) } ?? brushTransparente
        if let colores { vista.screen.foreground = brush(colores.texto) }
        else { _ = try? vista.screen.clearValue(TextBlock.foregroundProperty) }
        vista.aplicarSeleccion(tema?.selection)
    }

    private func brush(_ c: RGB) -> SolidColorBrush {
        if let known = pinceles[c] { return known }
        func channel(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v.rounded()))) }
        let made = SolidColorBrush(Color(a: 255, r: channel(c.r), g: channel(c.g), b: channel(c.b)))
        pinceles[c] = made
        return made
    }

    // MARK: - ajustes

    /// El selector de color de NetDeck; al cerrarlo (nil = cancelado) vuelve la hoja pequeña que hubiera debajo.
    func elegirColor(_ actual: RGB, terminar: @escaping (RGB?) -> Void) {
        let debajo = subhoja.vista
        selectorColor.mostrar(actual, estilo: estilo) { [weak self] color in
            self?.mostrarSubhoja(debajo)
            terminar(color)
        }
        mostrarSubhoja(selectorColor.view)
    }

    /// `seccion` nil: donde se quedó.
    func showAjustes(_ seccion: String? = nil) {
        estado = ""
        MainActor.assumeIsolated {
            credenciales.refresh()
            ajustes.mostrar(seccion)
            showPanel(ajustes.view)
        }
    }

    func showAcercaDe() {
        Task { @MainActor [weak self] in
            let r = await Pregunta.principal.run("Terminal NetDeck", L("Versión \(UpdateChecker.currentVersion)"),
                                                 botones: [L("Buscar actualizaciones…"), L("Cerrar")], id: "AcercaDe")
            if r.boton == 0 { self?.checkUpdates() }
        }
    }

    /// Cómo se escriben solas las contraseñas en una pestaña: sólo donde las pide un equipo (`route.usesPasswords`).
    private func modoClaves(_ route: ConnectionRoute) -> PasswordAutomation.Mode {
        isDemo || !route.usesPasswords ? .off : settings.modoClaveEquipo
    }

    /// Lo que la pestaña pide a la ventana sobre sus contraseñas y lo que le pregunta.
    private func prepararClaves(_ tab: PestanaTerminal) {
        MainActor.assumeIsolated {
            let pw = tab.passwords
            pw.onlySuggestDevices = tab.route.manualHop == true
            pw.candidates = { [weak self, weak pw] peticion in
                guard let self, let pw else { return [] }
                return sessions.credentialCandidates(for: peticion, commandOf: pw, defaultCredential: settings.credencialPorDefecto)
            }
            pw.onOfferChange = { [weak self, weak tab] oferta in
                // (la oferta se ha ido: su llave también, como en el Mac)
                if oferta == nil {
                    switch tab?.avisoClave {
                    case .suggested, .manual: tab?.avisoClave = nil
                    default: break
                    }
                }
                self?.pintarAvisosClave()
            }
        }
        tab.ajustes = { [weak self] in
            guard let s = self?.settings else { return (false, false, false) }
            return (s.contrasenaAutomatica, s.ofrecerGuardar, s.enviarIdioma)
        }
        tab.ofreceGuardar = { [weak self] in self.map { $0.settings.ofrecerGuardar && !$0.isDemo } ?? false }
        tab.alSuceso = { [weak self, weak tab] suceso in
            guard let self, let tab else { return }
            if let texto = suceso.status(in: titulo(tab)) { estado = texto }
            tab.avisoClave = suceso.notice
            if case .failed = suceso { MainActor.assumeIsolated { self.credenciales.refreshBlocked() } }
            if let aviso = suceso.notice { caducarAviso(aviso, de: tab) }
        }
        tab.alEntrar = { [weak self, weak tab] in if let self, let tab { ofrecerTecleada($0, de: tab) } }
        tab.alFallar = { [weak self] in self?.estado = $0 }
        tab.alPreguntar = { [weak self, weak tab] q in
            guard let self, let tab, !tab.cerrada else { return false }
            let pregunta = ventanasPestana[ObjectIdentifier(tab)]?.pregunta ?? .principal
            let si = q.dangerous
                ? await pregunta.run(q.title, q.message, botones: [L("Cancelar"), q.accept], destructivo: 1, id: "Conexion").boton == 1
                : await pregunta.confirmar(q.title, q.message, ok: q.accept, id: "Conexion")
            return si && !tab.cerrada
        }
        tab.porElSalto = { [weak self, weak tab] in
            guard let self, let tab else { return nil }
            return MainActor.assumeIsolated {
                do { return try self.sessions.typedHop(for: tab.route) } catch {
                    DebugLog.log("salto", error.localizedDescription)
                    return nil
                }
            }
        }
    }

    /// La llave se va sola a los 20 s de verse la pestaña, como el panel del Mac; la propuesta espera: es una pregunta.
    private func caducarAviso(_ aviso: PasswordAutomation.Event, de tab: PestanaTerminal) {
        if case .suggested = aviso { return }
        Task { @MainActor [weak tab] in
            repeat { try? await Task.sleep(for: .seconds(20)) } while tab?.avisoClave == aviso && tab?.visible == false
            if tab?.avisoClave == aviso { tab?.avisoClave = nil }
        }
    }

    /// `offerToSave` del Mac: guardar la que se acaba de teclear, hasta que venza (el secreto no se queda en memoria).
    private func ofrecerTecleada(_ clave: TypedPassword.Candidate, de tab: PestanaTerminal) {
        guard settings.ofrecerGuardar, !isDemo, subhoja.vista !== MainActor.assumeIsolated({ hojaCredencial.view }),
              let oferta = MainActor.assumeIsolated({ TypedOffer(clave, in: tab) }) else { return }
        let id = ObjectIdentifier(tab)
        tecleadas[id] = oferta
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0, oferta.expires.timeIntervalSinceNow)))
            if self?.tecleadas[id]?.id == oferta.id { self?.tecleadas[id] = nil }
        }
    }

    /// «Guardar…» en el aviso: el formulario del Llavero, ya con ella. Con otra hoja abierta, el aviso se queda.
    private func guardarTecleada(_ tab: PestanaTerminal) {
        let id = ObjectIdentifier(tab)
        guard let oferta = tecleadas[id] else { return }
        guard !modal else { estado = L("✗ Cierra la ventana abierta antes de guardar la contraseña"); return }
        tecleadas[id] = nil
        MainActor.assumeIsolated {
            let usuario = oferta.session.flatMap { sessions.profile(named: $0)?.effectiveUser } ?? ""
            nuevaCredencial(.init(namedOnly: true, name: oferta.name, password: oferta.secret, usualUser: usuario)) { [weak self] ref, mensaje in
                guard let self else { return }
                estado = [mensaje, asignarTecleada(ref.account, a: oferta.session)].compactMap { $0 }.joined(separator: " · ")
            }
        }
        if ventanasPestana[id] != nil { try? window?.activate() }
    }

    /// Guardada: si su sesión no tenía contraseña (ni la del grupo), se le asigna (`assignSaved` del Mac).
    private func asignarTecleada(_ nombre: String, a sesion: String?) -> String? {
        guard let sesion, !isDemo, let archivo = archivoEditable()?.assigning(nombre, to: sesion, known: { ref in
            MainActor.assumeIsolated { self.credenciales.mayContain(ref) }
        }), persistirSesiones(archivo) else { return nil }
        return L("asignada a la sesión «\(sesion)»")
    }

    /// El panel flotante de cada terminal a la vista (`SessionNotices` del Mac), también en las ventanas sueltas.
    func pintarAvisosClave() {
        func pintar(_ aviso: AvisoClave, _ tab: PestanaTerminal?) {
            aviso.pintar(estilo, aviso: tab?.avisoClave, oferta: MainActor.assumeIsolated { tab?.passwords.offer },
                         tecleada: tab.flatMap { tecleadas[ObjectIdentifier($0)] })
        }
        for (index, aviso) in avisosClave.enumerated() { pintar(aviso, terminalEn(index)) }
        for suelta in ventanasPestana.values { pintar(suelta.aviso, suelta.session) }
    }

    private func conectarAviso(_ aviso: AvisoClave, _ tab: @escaping () -> PestanaTerminal?) {
        aviso.alElegir = { [weak self] ref, oferta in
            if let self, let tab = tab() { auto { $0.choosePassword(ref, offer: oferta, in: tab) } }
        }
        aviso.alCerrar = { [weak self] in
            tab()?.descartar()
            self?.pintarAvisosClave()
        }
        aviso.alGuardar = { [weak self] in if let tab = tab() { self?.guardarTecleada(tab) } }
        aviso.alNoGuardar = { [weak self] in if let tab = tab() { self?.tecleadas[ObjectIdentifier(tab)] = nil } }
    }

    func showHojaConexion() {
        hojaConexion.show(sesiones: MainActor.assumeIsolated { sessions.profiles.map { ($0.name, $0.displayName) } })
        showPanel(hojaConexion.view)
    }

    private func windowsEnClaro() -> Bool {
        guard let fondo = try? aparienciaWindows.getColorValue(.background) else { return false }
        return RGB(Double(fondo.r), Double(fondo.g), Double(fondo.b)).luminance > 0.5
    }

    /// Cada cambio de Ajustes se aplica y se guarda al momento, como en el Mac.
    func saveAjustes(_ new: AjustesTerminal) {
        let new = new.conTamanoDelTema()
        let otroInicio = new.sesionInicio != settings.sesionInicio
        settings = new
        for tab in todas { tab.cambiarModo(modoClaves(tab.route)) }
        if !isDemo { new.guardar() }
        applySettings(new)
        if otroInicio { buildSidebar() }
        MainActor.assumeIsolated { ajustes.refrescar() }
    }

    /// Fuente y tamano al terminal; el tema, a la ventana (Sistema = el de Windows).
    private func applySettings(_ a: AjustesTerminal) {
        defer {
            refrescarEtiquetas()
            actualizarPortada()
        }
        DebugLog.enabled = a.depuracion
        updateSplitLayout()
        let temaTerminal = a.temaPersonalizado()
        applyTerminalTheme(temaTerminal)
        for (i, vista) in vistas.enumerated() {
            vestirTerminal(vista, terminalesVisibles.indices.contains(i) ? terminalesVisibles[i] : nil)
        }
        for detached in ventanasPestana.values { vestirTerminal(detached.vista, detached.session) }
        reloadHighlight()
        for tab in ventanasPestana.values { resizeDetached(tab) }
        // El fondo, las barras y claro/oscuro salen del tema (como en el Mac); el marco sólo se rehace si cambia.
        window?.systemBackdrop = nil
        let temaInterfaz = temaTerminal ?? EstiloMac(tema: nil).tema
        let fuente = a.fuenteInterfazActual(tema: temaInterfaz)
        if temaMarco != temaInterfaz || fuenteMarco != fuente {
            temaMarco = temaInterfaz
            fuenteMarco = fuente
            aplicarMarco(temaInterfaz, fuente: fuente)
            for separada in ventanasPestana.values { styleDetached(separada) }
            for vista in vistas { vista.estiloRegistro = estilo }
            marcaEstado.estilo = estilo
            actualizarCabecerasDivision()
        }
        // Botones de órdenes: arriba (bajo las pestañas), abajo (sobre la barra de estado) u ocultos.
        barraBotonesFondo.visibility = a.posicionBotones == "oculta" ? .collapsed : .visible
        Grid.setRow(barraBotonesFondo, Int32(a.posicionBotones == "abajo" ? 3 : 1))
        barraBotonesFondo.borderThickness = a.posicionBotones == "abajo"
            ? Thickness(left: 0, top: 1, right: 0, bottom: 0) : Thickness(left: 0, top: 0, right: 0, bottom: 1)
        Grid.setRow(haloBotones, Int32(a.posicionBotones == "abajo" ? 3 : 1))
        estilo.separador(barraBotonesFondo, banda: haloBotones, orilla: a.posicionBotones == "abajo" ? .arriba : .abajo)
        if a.posicionBotones == "oculta" { haloBotones.visibility = .collapsed }
        if botonesPorGruposAplicado != a.botonesPorGrupos {
            botonesPorGruposAplicado = a.botonesPorGrupos
            construirBarraBotones()
        }
        if iconosConOcultosAplicados != a.barra {
            iconosConOcultosAplicados = a.barra
            construirIconos()
        }
        mostrarLateral(a.listaSesiones)
        resize()
    }

    /// Guarda la sesion: en demo solo en memoria; en real, en el ssh_config de NetDeck. Devuelve true si se guardo.
    private func saveSession(_ session: EditableSession, replacing original: String?) -> Bool {
        // (un nombre con espacios ya llega como «# @nombre» con su alias: lo demás lo dice `problems()` al guardar)
        guard !session.name.isEmpty else {
            estado = L("El nombre es obligatorio")
            return false
        }
        guard var file = archivoEditable() else { return false }
        if let original, let index = file.sessions.firstIndex(where: { $0.name == original }) {
            file.sessions[index] = session
        } else {
            file.sessions.append(session)
        }
        guard persistirSesiones(file) else { return false }
        showPanel(nil)
        estado = L("Sesión «\(session.displayName)» guardada")
        return true
    }

    func archivoEditable() -> SessionFile? {
        if isDemo { return library }
        do {
            let url = SessionFile.defaultURL
            return FileManager.default.fileExists(atPath: url.path) ? try SessionFile(contentsOf: url) : SessionFile()
        } catch {
            estado = L("No se puede leer el archivo de sesiones: \(error.localizedDescription)")
            return nil
        }
    }

    var rutaSesiones: String { isDemo ? L("(demo: sólo en memoria)") : AppPaths.tilde(SessionFile.defaultURL.path) }

    /// Lo que guarda el gestor de sesiones: el archivo entero, sin parar la ventana. El motivo, si no se ha podido.
    @MainActor
    func guardarSesiones(_ file: SessionFile) async -> String? {
        if isDemo {
            library = file
            sessions = SessionManager(profiles: SSHConfigParser().parse(file.render()))
        } else {
            if let error = await file.saveInBackground(including: SessionManager.defaultConfigURL, backup: .standard) {
                ErrorLog.error("sesiones", "guardar: \(error)")
                estado = "✗ \(error)"
                return error
            }
            sessions.load(from: SessionFile.defaultURL)
        }
        buildSidebar()
        estado = L("Sesiones guardadas (\(file.sessions.count))")
        return nil
    }

    private func persistirSesiones(_ file: SessionFile) -> Bool {
        if let problem = file.problems().first {
            estado = problem
            return false
        }
        if isDemo {
            library = file
            MainActor.assumeIsolated {
                sessions = SessionManager(profiles: SSHConfigParser().parse(file.render()))
            }
        } else {
            let config = MainActor.assumeIsolated { SessionManager.defaultConfigURL }
            if let error = file.save(including: config, backup: .standard) {
                estado = L("No se puede guardar: \(error)")
                return false
            }
            MainActor.assumeIsolated { sessions.load(from: SessionFile.defaultURL) }
        }
        buildSidebar()
        return true
    }

    /// Una sesion del ssh_config leido (sidebar) como sesion editable, para el modo demo o si no esta en el archivo.
    private static func editable(from perfil: SessionProfile) -> EditableSession {
        var session = EditableSession(group: perfil.group ?? "General", name: perfil.name)
        session.label = perfil.label ?? ""
        session.kind = perfil.transport
        session.host = perfil.hostName ?? ""
        session.user = perfil.user ?? ""
        session.port = perfil.port.map(String.init) ?? EditableSession.defaultPort(perfil.transport)
        session.jump = perfil.proxyJump.joined(separator: ",")
        session.summary = perfil.summary ?? ""
        session.legacy = perfil.legacy
        session.serial = perfil.serial ?? SerialLine()
        session.credential = perfil.namedCredential ?? ""
        session.terminal = perfil.terminal
        return session
    }

    @discardableResult
    func openProfile(_ perfil: SessionProfile) -> PestanaTerminal? {
        do {
            let ruta = try MainActor.assumeIsolated { try sessions.route(to: perfil) }
            do { try SessionLists.noteRecent(perfil.name, in: recientesURL) } catch {
                ErrorLog.error("recientes", "no se han podido guardar: \(error.localizedDescription)")
            }
            sesionLateral = perfil.name
            let tab = open(ruta)
            buildSidebar()
            return tab
        } catch {
            estado = L("No se puede abrir \u{00AB}\(perfil.name)\u{00BB}: \(error.localizedDescription)")
            return nil
        }
    }

    /// El explorador de una sesion SSH o SFTP del ssh_config.
    private func openSFTPProfile(_ perfil: SessionProfile) {
        do {
            var ruta = try MainActor.assumeIsolated { try sessions.route(to: perfil) }
            if ruta.transport == .ssh { ruta = try SFTPPanel.route(for: ruta) }
            openSFTP(ruta)
        } catch {
            estado = L("No se puede abrir \u{00AB}\(perfil.name)\u{00BB}: \(error.localizedDescription)")
        }
    }

    func configDemoSSH() throws -> URL {
        let url = AppPaths.home.appendingPathComponent("ssh_config")
        let conocidos = AppPaths.home.appendingPathComponent("known_hosts").path.replacingOccurrences(of: "\\", with: "/")
        let ajustes = """
        UserKnownHostsFile "\(conocidos)"
        GlobalKnownHostsFile none
        IdentityAgent none
        IdentityFile none
        ConnectTimeout 8

        """
        try SafeFile.write(ajustes + "\n" + library.render(), to: url)
        return url
    }

    /// El entorno de un ssh sin pestaña (túneles, explorador SFTP): si hace falta una contraseña, el askpass la pide en
    /// una ventana. `sesion`: la suya, para saldar luego las que haya dado (nil, sin askpass).
    func entornoSinPestana(_ ruta: ConnectionRoute, config: String?) -> (env: [String: String], sesion: Foundation.UUID?) {
        var env = TerminalEnvironment.prepare(ProcessInfo.processInfo.environment, forSSH: true, sendLocale: settings.enviarIdioma)
        let helper = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("NetDeckAskpass.exe")
        guard !isDemo, ruta.usesPasswords, FileManager.default.fileExists(atPath: helper.path) else { return (env, nil) }
        let sesion = Foundation.UUID()
        env.merge(Askpass.environment(executable: helper.path, configPath: config, session: sesion,
                                      manual: !settings.contrasenaAutomatica, profile: ruta.sessionName, route: ruta)) { $1 }
        env[Askpass.windowFlag] = "1"
        if !settings.ofrecerGuardar { env[Askpass.noOfferSaveFlag] = "1" }
        // (ASFW_ANY: la ventana es de un nieto, ssh → askpass; sin permiso, Windows la dejaría detrás, sin el teclado)
        _ = AllowSetForegroundWindow(DWORD.max)
        return (env, sesion)
    }

    /// Como `quickConnect` del Mac: por un salto, una sesión por su nombre o usuario@equipo[:puerto].
    func conectarRapido(_ texto: String, salto: String, usuario: String? = nil, transport: SessionProfile.Transport = .ssh) {
        let equipo = texto.trimmingCharacters(in: .whitespaces)
        guard !equipo.isEmpty else { return }
        if !salto.isEmpty {
            do {
                let ruta = try MainActor.assumeIsolated {
                    try sessions.jumpShortcut(to: equipo, via: salto, user: usuario, transport: transport)
                }
                open(ruta)
            } catch {
                estado = "\u{2717} \(error.localizedDescription)"
            }
        } else if let perfil = MainActor.assumeIsolated({ sessions.profile(typed: equipo) }) {
            openProfile(perfil)
        } else if var destino = Endpoint(parsing: equipo) {
            if destino.user == nil { destino.user = usuario }
            open(ConnectionRoute(title: destino.host, target: destino, transport: transport))
        } else {
            estado = L("✗ «\(equipo)» no es una sesión ni usuario@equipo")
        }
    }

    /// ssh no se entiende con un equipo viejo («no matching key exchange method found. Their offer: …»). Si es una sesión
    /// guardada sin «Equipo antiguo» y eso lo arregla, se ofrece activarlo en esa sesión (sólo en ella) y volver a conectar.
    private func ofrecerEquipoAntiguo(_ route: ConnectionRoute, _ rechazo: LegacySSH.Refusal) {
        guard !rechazo.fixable else {
            ofrecerEquipoAntiguoGuardado(route, rechazo)
            return
        }
        estado = "\u{2717} " + L("\(route.title) sólo ofrece \(rechazo.offer): ni con «Equipo antiguo» lo acepta este ssh")
    }

    private func ofrecerEquipoAntiguoGuardado(_ route: ConnectionRoute, _ rechazo: LegacySSH.Refusal) {
        guard !isDemo, let nombre = route.sessionName,
              let guardada = archivoEditable()?.sessions.first(where: { $0.name == nombre }) else {
            estado = "\u{2717} " + L("\(route.title) es un equipo antiguo (\(rechazo.offer)): guárdalo como sesión y activa «Equipo antiguo»")
            return
        }
        guard !guardada.legacy, !modal else { return }
        Task { @MainActor [weak self] in
            guard await Pregunta.principal.confirmar(
                L("«\(route.title)» es un equipo antiguo"),
                L("Sólo acepta algoritmos SSH que ya no se usan de serie (\(rechazo.offer)). Con «Equipo antiguo» esta sesión los permite; las demás no cambian. Se puede quitar en el editor de la sesión."),
                ok: L("Activar y volver a conectar"), id: "EquipoAntiguo"),
                let self, var ahora = archivoEditable()?.sessions.first(where: { $0.name == nombre }) else { return }
            ahora.legacy = true
            guard saveSession(ahora, replacing: nombre), let perfil = sessions.profile(named: nombre) else { return }
            openProfile(perfil)
        }
    }

    @discardableResult
    func open(_ route: ConnectionRoute, perfil: TerminalProfile? = nil, conectar: Bool = true) -> PestanaTerminal? {
        guard !esperaAlRenombrado() else { return nil }
        if !isDemo { SessionFile.repairPermissions() }
        guard route.transport != .ftp || route.jumps.isEmpty else {
            estado = L("FTP requiere una conexión directa")
            return nil
        }
        // (una pestaña guardada: el salto del ssh_config de ahora)
        let route = MainActor.assumeIsolated { sessions.refreshConfigJumps(route) }
        let config = isDemo && !route.isLocal && route.transport != .serial
            ? (try? configDemoSSH()) : MainActor.assumeIsolated { sessions.source }
        let perfil = perfil ?? route.transientProfile
            ?? MainActor.assumeIsolated { route.sessionName.flatMap { sessions.profile(named: $0)?.terminal } } ?? TerminalProfile()
        let tab = PestanaTerminal(route: route, config: config, perfil: perfil, modo: modoClaves(route), ledger: ledgerClaves)
        let queue = window?.dispatcherQueue
        tab.observe(enqueue: { accion in (try? queue?.tryEnqueue { accion() }) == true },
                    changed: { [weak self, weak tab] in if let self, let tab { haSalido(en: tab) } })
        tab.alRechazoAntiguo = { [weak self] in self?.ofrecerEquipoAntiguo(route, $0) }
        tab.alCambiarEstado = { [weak self, weak tab] in if let self, let tab { cambiaEstado(tab) } }
        aplicarPerfil(tab)
        terminals.append(tab)
        if SFTPPanel.isBrowserTab(route) { prepararPestanaExplorador(tab) }
        prepararClaves(tab)
        aplicarResaltado(tab)
        if settings.grabarSesiones { empezarRegistro(tab) }
        if SFTPPanel.offers(route), ajustesSFTP.layout(for: SFTPPanel.key(for: route)).visible { prepararLateralSFTP(tab) }
        select(tab)                                              // (primero su tamaño; luego, la conexión)
        if tab.explorador == nil, conectar { tab.conectar() }
        if route.usesPasswords { estado = L("Conectando a \(route.title)…") }
        return tab
    }

    /// Ha llegado texto a una pestaña.
    private func haSalido(en tab: PestanaTerminal) {
        // (el panel SFTP lateral se conecta cuando entra el terminal y, como en el Mac, sólo se cierra con la pestaña)
        MainActor.assumeIsolated { lateralSFTP.haEntrado(tab) }
        if let suelta = ventanasPestana[ObjectIdentifier(tab)] { return renderDetached(suelta) }
        if let index = terminalesVisibles.firstIndex(where: { $0 === tab }) { render(index) }
    }

    /// Ha cambiado cómo está o cómo se llama. Sin rehacer la tira ni la lista: WinUI da el clic al soltar el ratón y, si el
    /// botón que se está pulsando ya es otro, se pierde.
    private func cambiaEstado(_ tab: PestanaTerminal) {
        guard !tab.cerrada else { return }
        pintoresPestana[ObjectIdentifier(tab)]?()
        MainActor.assumeIsolated { lateralSFTP.haEntrado(tab) }     // (el prompt se reconoce después de llegar su texto)
        for (sesion, _, _, punto) in botonesSesion { punto.visibility = abierta(sesion) ? .visible : .collapsed }
        if let suelta = ventanasPestana[ObjectIdentifier(tab)] {
            suelta.titulo.text = titulo(tab)
            suelta.window.title = "Terminal NetDeck · " + titulo(tab)
        }
        pintarAvisosClave()
        actualizarMultiExec()
    }

    func select(_ session: PestanaTerminal?, focus: Bool = true) {
        if let session, let index = terminalesVisibles.firstIndex(where: { $0 === session }) {
            panelActivo = index
        } else if let modo = modoDivision {
            vistaGuardada = (modo, terminalesVisibles.compactMap { $0 })
            modoDivision = nil
            terminalesVisibles = [session]
            panelActivo = 0
            updateSplitLayout()
        } else {
            terminalesVisibles = [session]
        }
        selected = session
        construirPestanas()
        actualizarCabecerasDivision()
        actualizarMultiExec()
        mostrarLateralSFTP()
        buildSidebar()
        resize()
        render()
        if focus { focusTerminal() }
    }

    /// Pestañas como las del Mac: de 29 de alto y todas igual de anchas (96 a 200), con chaflán en neón y esquinas
    /// redondeadas en los demás, con el punto de estado, el título y la ✕ en la elegida; la elegida, del color de la
    /// pestaña del tema y con su halo; las demás, del panel.
    func construirPestanas() {
        defer { guardarPestanas() }
        // (rehacer la tira la deja en el principio: se conserva dónde estaba, que ahora se rehace también al conectar)
        let desplazamiento = tabsScroll.horizontalOffset
        for pestana in terminals {
            pestana.visible = terminalesVisibles.contains { $0 === pestana } || ventanasPestana[ObjectIdentifier(pestana)] != nil
        }
        tabs.children.clear()
        halosPestanas = []
        pintoresPestana = [:]
        botonesPestana = []
        var vistaElegida: Grid?
        if panelDividido || vistaGuardada != nil { tabs.children.append(chipVista()) }
        anchoPestana = anchoDeCadaPestana()
        for pestana in terminals {
            let vista = chipPestana(pestana)
            tabs.children.append(vista)
            if pestana === selected { vistaElegida = vista }
        }
        // Con muchas pestañas, la elegida se quedaba fuera por la derecha: al cambiar de pestaña, la tira va hasta ella.
        if let vistaElegida, pestanaALaVista != selected.map(ObjectIdentifier.init) {
            pestanaALaVista = selected.map(ObjectIdentifier.init)
            try? tabs.updateLayout()
            try? vistaElegida.startBringIntoView()
        } else if desplazamiento > 0 {
            try? tabs.updateLayout()
            _ = try? tabsScroll.changeView(desplazamiento, nil, nil, true)
        }
    }

    /// `SplitChip` del Mac: la vista dividida, encendida mientras se ve y a un clic desde una pestaña suelta.
    private func chipVista() -> Grid {
        let e = estilo
        let cuenta = panelDividido ? terminalesVisibles.compactMap { $0 }.count : (vistaGuardada?.paneles.count ?? 0)
        let color = panelDividido ? EstiloMac.pincel(e.tema.background.opaque) : e.acento
        let contenido = StackPanel()
        contenido.orientation = .horizontal
        contenido.spacing = 6
        contenido.children.append(EstiloMac.icono(Glifo.dividir, tamano: 11, color: color))
        let texto = EstiloMac.letra(L("VISTA ×\(cuenta)"), tamano: 11, peso: 700, color: color)
        texto.characterSpacing = e.espaciado(11, 1)
        contenido.children.append(texto)
        let chip = Button()
        chip.content = contenido
        chip.height = 29
        chip.padding = Thickness(left: 11, top: 0, right: 11, bottom: 0)
        chip.verticalAlignment = .center
        AutomationProperties.setAutomationId(chip, "MostrarVista")
        AutomationProperties.setName(chip, L("Pantalla dividida"))
        ToolTipService.setToolTip(chip, L("Pantalla dividida · clic derecho: volver a pestañas sueltas"))
        let halo = Halo(envolviendo: chip)
        halosPestanas.append(halo)
        e.formaPestana(chip, halo: halo, relleno: panelDividido ? e.acento : e.panel(alfa: 0.7),
                       encima: panelDividido ? e.acento : e.panel(alfa: 0.95), pulsado: e.acento(alfa: 0.3))
        e.halo(para: halo, color: e.acento.color, opacidad: 0.6, radio: 8, esquinas: e.esquinasPestana, encendido: panelDividido)
        chip.click.addHandler { [weak self] _, _ in
            guard let self, !panelDividido else { return }
            toggleSplit()
        }
        chip.contextFlyout = menu { app in [.orden(L("Volver a pestañas sueltas")) { app.soltarVista() }] }
        return halo.vista
    }

    /// `TabChip` del Mac, con sus medidas.
    private func chipPestana(_ candidate: PestanaTerminal) -> Grid {
        let e = estilo
        let elegida = candidate === selected, enVista = enLaVista(candidate)
        let color = elegida ? e.sobrePestana : e.acento2, tinta = elegida ? e.tema.onTab : e.tema.accent2
        func separada(_ pieza: FrameworkElement) -> FrameworkElement {
            pieza.margin = Thickness(left: 7, top: 0, right: 0, bottom: 0)
            return pieza
        }
        let punto = Grid()
        punto.verticalAlignment = .center
        // (en la vista dividida, su icono antes del título)
        let marcaVista: FrameworkElement = enVista ? separada(EstiloMac.icono(Glifo.dividir, tamano: 9, color: color)) : Border()
        // (el «•» ámbar de «ha salido algo mientras no la veías»)
        let marcaActividad = separada(EstiloMac.letra("\u{2022}", tamano: 13, peso: 900, color: e.aviso))
        let marcaClave = separada(EstiloMac.icono(Glifo.llave, tamano: 10, color: e.aviso))
        let titulo = EstiloMac.letra(self.titulo(candidate), tamano: 12, peso: 600, color: color)
        titulo.textTrimming = .characterEllipsis
        // (como el Mac: la ✕ en la activa y, en las demás, al pasar el ratón; sin ella el título se lleva el hueco)
        let cerrar = Button()
        cerrar.content = EstiloMac.icono(Glifo.cerrar, tamano: 9, color: color)
        cerrar.background = e.transparente
        cerrar.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        cerrar.cornerRadius = EstiloMac.radio(e.tema.style == .neon ? 3 : 5)
        cerrar.width = 24
        cerrar.minHeight = 0
        cerrar.height = 24
        cerrar.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        cerrar.visibility = elegida ? .visible : .collapsed
        EstiloMac.conservarColores(cerrar, encima: EstiloMac.pincel(tinta, alfa: 0.16), pulsado: EstiloMac.pincel(tinta, alfa: 0.32))
        AutomationProperties.setAutomationId(cerrar, elegida ? "CerrarPestana" : "CerrarPestana_\(self.titulo(candidate))")
        ToolTipService.setToolTip(cerrar, L("Cerrar la pestaña"))
        cerrar.click.addHandler { [weak self, weak candidate] _, _ in
            guard let candidate else { return }
            self?.cerrarPestana(candidate)
        }
        let contenido = filaLateral(columnas: [.auto, .auto, .star, .auto, .auto, .auto])
        colocar([punto, marcaVista, separada(titulo), marcaActividad, marcaClave, separada(cerrar)], en: contenido)
        let tab = Button()
        tab.content = contenido
        tab.minWidth = 0
        tab.width = anchoPestana
        tab.height = 29
        tab.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)

        // Las marcas, los márgenes y el título, cortado por el centro en el sitio que dejan. (Sólo toca lo de dentro: lo
        // llama también el ratón sobre la propia pestaña, y con ella dentro no se soltaría nunca.)
        let ajustar = { [weak self, weak candidate] in
            guard let self, let candidate else { return }
            let estrecha = anchoPestana < 130, conCierre = cerrar.visibility == .visible
            let izquierda = estrecha ? 9.0 : 12, derecha = max(0, (estrecha ? 11.0 : 16) - (conCierre ? 7.5 : 0))
            contenido.padding = Thickness(left: izquierda, top: 0, right: derecha, bottom: 0)
            marcaActividad.visibility = candidate.actividad ? .visible : .collapsed
            marcaClave.visibility = candidate.avisoClave == nil ? .collapsed : .visible
            let sitio = anchoPestana - izquierda - derecha - (formasSinColor ? 11 : 7) - 7 - (enVista ? 17 : 0)
                - (candidate.actividad ? 13 : 0) - (candidate.avisoClave == nil ? 0 : 17) - (conCierre ? 31 : 0)
            titulo.text = self.titulo(candidate).truncatedMiddle { texto in
                titulo.text = texto
                try? titulo.measure(Size(width: 10000, height: 100))
                return Double(titulo.desiredSize.width) - 7 <= sitio           // (7: su margen)
            }
        }
        // (verde conectada, ámbar conectando, rojo cerrada: `TabStatus`, igual que el Mac)
        let pintar = { [weak self, weak candidate] in
            guard let self, let candidate else { return }
            let estadoPestana = candidate.estadoPestana(aviso: candidate.avisoClave != nil)
            punto.children.clear()
            if formasSinColor {
                punto.children.append(EstiloMac.letra(Self.forma(estadoPestana), tamano: 10, peso: 700,
                                                      color: EstiloMac.pincel(estadoPestana.color(e.tema))))
            } else {
                punto.children.append(e.punto(EstiloMac.color(estadoPestana.color(e.tema)), diametro: 7, opacidad: 0.8, radio: 3))
            }
            ajustar()
            ToolTipService.setToolTip(contenido, candidate.place.path(candidate.route) + " \u{00B7} " + estadoPestana.text)
            AutomationProperties.setName(tab, self.titulo(candidate))
            AutomationProperties.setName(cerrar, L("Cerrar «\(self.titulo(candidate))»"))
            AutomationProperties.setHelpText(tab, [estadoPestana.text, candidate.actividad ? L("con salida nueva") : nil,
                                                   enVista ? L("en la vista dividida") : nil].compactMap { $0 }.joined(separator: ", "))
        }
        if !elegida {
            tab.pointerEntered.addHandler { _, _ in cerrar.visibility = .visible; ajustar() }
            tab.pointerExited.addHandler { _, _ in cerrar.visibility = .collapsed; ajustar() }
        }
        let halo = Halo(envolviendo: tab)
        halosPestanas.append(halo)
        e.formaPestana(tab, halo: halo, relleno: elegida ? e.pestana : e.panel(alfa: 0.6),
                       encima: elegida ? e.pestana : e.panel(alfa: 0.95), pulsado: elegida ? e.pestana : e.acento(alfa: 0.4))
        e.halo(para: halo, color: e.pestana.color, opacidad: 0.6, radio: 8, esquinas: e.esquinasPestana, encendido: elegida)
        tab.horizontalContentAlignment = .stretch
        tab.verticalAlignment = .center
        pintar()
        pintoresPestana[ObjectIdentifier(candidate)] = pintar
        botonesPestana.append(tab)
        tab.click.addHandler { [weak self, weak candidate] _, _ in
            guard let candidate else { return }
            self?.select(candidate)
        }
        tab.contextFlyout = menuDePestana(candidate)
        return halo.vista
    }

    private func menuDePestana(_ tab: PestanaTerminal) -> Flyout {
        menu(ancho: 250) { [weak tab] app in tab.map(app.opcionesPestana) ?? [] }
    }

    private func reordenar(_ tab: PestanaTerminal, en destino: Int) {
        guard let origen = terminals.firstIndex(where: { $0 === tab }), !terminals.isEmpty else { return }
        let objetivo = min(terminals.count - 1, max(0, destino))
        guard origen != objetivo else { return }
        terminals.remove(at: origen)
        terminals.insert(tab, at: objetivo)
        construirPestanas()
    }

    private func punteroFueraDeVentana() -> Bool {
        guard let appWindow = window?.appWindow else { return false }
        var punto = POINT(x: 0, y: 0)
        guard GetCursorPos(&punto) else { return false }
        let origen = appWindow.position
        let tamano = appWindow.size
        return punto.x < origen.x || punto.y < origen.y
            || punto.x >= origen.x + tamano.width || punto.y >= origen.y + tamano.height
    }

    // Button marca PointerPressed/Released como manejados y WinUI no los entrega a handlers normales, así que el
    // arrastre no se apoya en eventos: se sondea el ratón con Win32 y se localiza la pestaña por geometría.
    private func configurarArrastrePestanas() {
        Task { [weak self] in
            while true {
                try? await Task.sleep(nanoseconds: 16_000_000)
                guard let self else { return }
                _ = try? self.window?.dispatcherQueue?.tryEnqueue { [weak self] in self?.sondearArrastre() }
            }
        }
    }

    private func puntoEnVentana(_ cursor: POINT) -> (x: Double, y: Double)? {
        // (la ventana bajo el cursor, no la activa: si la ventana está en segundo plano, el clic que la activa también arranca el arrastre)
        guard let sobre = WindowFromPoint(cursor), let hwnd = GetAncestor(sobre, UINT(GA_ROOT)),
              let appWindow = window?.appWindow else { return nil }
        var proceso: DWORD = 0
        GetWindowThreadProcessId(hwnd, &proceso)
        var marco = RECT()
        guard proceso == GetCurrentProcessId(), GetWindowRect(hwnd, &marco),
              abs(Int(marco.left) - Int(appWindow.position.x)) <= 24,
              abs(Int(marco.top) - Int(appWindow.position.y)) <= 24 else { return nil }
        var punto = cursor
        guard ScreenToClient(hwnd, &punto) else { return nil }
        let escala = window?.content?.xamlRoot?.rasterizationScale ?? 1
        return (Double(punto.x) / escala, Double(punto.y) / escala)
    }

    private func origenEnVentana(_ elemento: UIElement) -> (x: Double, y: Double)? {
        guard let p = try? elemento.transformToVisual(nil)?.transformPoint(Point(x: 0, y: 0)) else { return nil }
        return (Double(p.x), Double(p.y))
    }

    private func pestana(en cursor: POINT) -> PestanaTerminal? {
        guard let punto = puntoEnVentana(cursor) else { return nil }
        let desfase = panelDividido || vistaGuardada != nil ? 1 : 0
        for (indice, hijo) in tabs.children.enumerated() {
            let posicion = indice - desfase
            guard posicion >= 0, posicion < terminals.count, let elemento = hijo as? FrameworkElement,
                  let origen = origenEnVentana(elemento) else { continue }
            let ancho = elemento.actualWidth, alto = elemento.actualHeight
            guard punto.x >= origen.x, punto.x < origen.x + ancho, punto.y >= origen.y, punto.y < origen.y + alto else { continue }
            let candidata = terminals[posicion]
            // (la ✕ está en la activa y, al pasar el ratón, en las demás: pulsarla no empieza un arrastre)
            if punto.x > origen.x + ancho - 34 { return nil }
            return candidata
        }
        return nil
    }

    private struct AnimacionArrastre {
        let sesion: PestanaTerminal
        var elementos: [FrameworkElement]
        var transformaciones: [TranslateTransform]
        var x: [Double]
        var ancho: [Double]
        var actual: [Double]
        var objetivo: [Double]
        var origen: Int
        var destino: Int
        var desplazamiento = 0.0
        var metaSoltar = 0.0
        var fuera = false
        var soltando = false
        var cuadros = 0
    }
    private var animacionArrastre: AnimacionArrastre?

    private func iniciarArrastre(_ sesion: PestanaTerminal) {
        if selected !== sesion { select(sesion, focus: false) }
        try? tabs.updateLayout()
        guard let panel = origenEnVentana(tabs), let origen = terminals.firstIndex(where: { $0 === sesion }) else { return }
        let desfase = panelDividido || vistaGuardada != nil ? 1 : 0
        var elementos: [FrameworkElement] = []
        var transformaciones: [TranslateTransform] = []
        var xs: [Double] = [], anchos: [Double] = []
        for (indice, hijo) in tabs.children.enumerated() where indice >= desfase {
            guard let elemento = hijo as? FrameworkElement, let punto = origenEnVentana(elemento) else { return }
            let transformacion = TranslateTransform()
            elemento.renderTransform = transformacion
            elementos.append(elemento)
            transformaciones.append(transformacion)
            xs.append(punto.x - panel.x)
            anchos.append(elemento.actualWidth)
        }
        guard elementos.count == terminals.count else { return }
        Canvas.setZIndex(elementos[origen], 10)
        let ceros = Array(repeating: 0.0, count: elementos.count)
        animacionArrastre = AnimacionArrastre(sesion: sesion, elementos: elementos, transformaciones: transformaciones,
                                              x: xs, ancho: anchos, actual: ceros, objetivo: ceros,
                                              origen: origen, destino: origen)
    }

    private func aplicarArrastre(_ a: inout AnimacionArrastre, congelar: Bool) {
        let n = a.elementos.count, d = a.origen
        if !congelar {
            let hueco = a.ancho[d] + tabs.spacing
            let borde = a.x[d] + a.desplazamiento
            var destino = d
            for k in 0..<n where k != d {
                var meta = 0.0
                if !a.fuera {
                    let medio = a.x[k] + a.ancho[k] / 2
                    // (por el borde de avance, no por el centro: la elegida es más ancha por la ✕ y con el centro no llegaba a la primera)
                    if k > d && medio <= borde + a.ancho[d] { meta = -hueco; destino += 1 }
                    else if k < d && medio >= borde { meta = hueco; destino -= 1 }
                }
                a.objetivo[k] = meta
            }
            a.destino = destino
        }
        for k in 0..<n where k != d {
            a.actual[k] += (a.objetivo[k] - a.actual[k]) * 0.35
            if abs(a.objetivo[k] - a.actual[k]) < 0.3 { a.actual[k] = a.objetivo[k] }
            a.transformaciones[k].x = a.actual[k]
        }
        a.transformaciones[d].x = a.desplazamiento
        a.elementos[d].opacity = a.fuera ? 0.4 : 1
    }

    private func animarArrastre(cursor: POINT, inicioX: Double) {
        guard var a = animacionArrastre, let ultimo = a.x.indices.last else { return }
        let escala = window?.content?.xamlRoot?.rasterizationScale ?? 1
        let d = a.origen
        let bruto = (Double(cursor.x) - inicioX) / escala
        a.desplazamiento = min(max(bruto, a.x[0] - a.x[d]), a.x[ultimo] + a.ancho[ultimo] - a.ancho[d] - a.x[d])
        a.fuera = punteroFueraDeVentana()
        aplicarArrastre(&a, congelar: false)
        animacionArrastre = a
    }

    private func terminarArrastre(_ sesion: PestanaTerminal) {
        guard var a = animacionArrastre else { construirPestanas(); return }
        if a.fuera && terminals.count > 1 {
            animacionArrastre = nil
            detach(sesion)
            if terminals.contains(where: { $0 === sesion }) { construirPestanas() }       // (no se ha podido: vuelve a su sitio)
            return
        }
        if a.fuera {
            a.fuera = false
            a.destino = a.origen
            a.objetivo = Array(repeating: 0.0, count: a.objetivo.count)
        }
        let d = a.origen, t = a.destino
        var meta = 0.0
        if t > d { for k in (d + 1)...t { meta += a.ancho[k] + tabs.spacing } }
        else if t < d { for k in t..<d { meta -= a.ancho[k] + tabs.spacing } }
        a.metaSoltar = meta
        a.soltando = true
        a.cuadros = 0
        animacionArrastre = a
    }

    private func avanzarSoltado() {
        guard var a = animacionArrastre else { return }
        a.cuadros += 1
        a.desplazamiento += (a.metaSoltar - a.desplazamiento) * 0.4
        let listo = abs(a.metaSoltar - a.desplazamiento) < 0.5 || a.cuadros > 14
        if listo { a.desplazamiento = a.metaSoltar }
        aplicarArrastre(&a, congelar: true)
        animacionArrastre = a
        guard listo else { return }
        animacionArrastre = nil
        if a.destino != a.origen {
            reordenar(a.sesion, en: a.destino)
        } else {
            Canvas.setZIndex(a.elementos[a.origen], 0)
        }
    }

    /// Lo que se ordena arrastrando ahora: la barra de botones o la lista de la hoja que esté delante.
    private var arrastresALaVista: [ArrastreOrden] {
        if subhoja.abierta || Pregunta.principal.abierta { return [] }
        guard let hoja = tarjeta.vista else { return [arrastreBarra] }
        if hoja === MainActor.assumeIsolated({ gestor.view }) { return [gestor.arrastre] }
        return hoja === MainActor.assumeIsolated({ ajustes.view }) ? [gestorAjustes.arrastre, editorBotones.arrastre] : []
    }

    private func sondearArrastre() {
        let abajo = (GetAsyncKeyState(Int32(VK_LBUTTON)) & Int16(bitPattern: 0x8000)) != 0
        defer { botonIzquierdoAbajo = abajo }
        if abajo { altSolo = false }                              // (Alt+clic, la selección rectangular)
        // (los botones de la barra y los del editor se ordenan arrastrando con este mismo sondeo)
        var cursorOrden = POINT(x: 0, y: 0)
        if GetCursorPos(&cursorOrden) {
            let punto = puntoEnVentana(cursorOrden)
            for arrastre in arrastresALaVista {
                arrastre.sondear(punto: punto, abajo: abajo, acabaDePulsar: abajo && !botonIzquierdoAbajo)
            }
        }
        if animacionArrastre?.soltando == true { avanzarSoltado(); return }
        var cursor = POINT(x: 0, y: 0)
        guard GetCursorPos(&cursor) else { return }
        if !abajo {
            guard let arrastre = arrastrePestana else { return }
            arrastrePestana = nil
            if arrastre.activo { terminarArrastre(arrastre.sesion) }
            return
        }
        if !botonIzquierdoAbajo {
            arrastrePestana = nil
            if let sesion = pestana(en: cursor) {
                arrastrePestana = (sesion, Double(cursor.x), Double(cursor.y), false)
            }
            return
        }
        guard var arrastre = arrastrePestana else { return }
        guard terminals.contains(where: { $0 === arrastre.sesion }) else { arrastrePestana = nil; return }
        if !arrastre.activo {
            guard hypot(Double(cursor.x) - arrastre.x, Double(cursor.y) - arrastre.y) >= 8 else { return }
            arrastre.activo = true
            arrastrePestana = arrastre
            iniciarArrastre(arrastre.sesion)
        }
        animarArrastre(cursor: cursor, inicioX: arrastre.x)
    }

    /// La pestaña elegida; sin ninguna y con otra ventana abierta, la ventana (⌘W del Mac).
    func closeSelected() {
        if let selected { cerrarPestana(selected) } else if VentanaWin32.hayOtraVentana() { pedirCierre() }
    }

    private func removeFromMain(_ tab: PestanaTerminal) {
        guard let index = terminals.firstIndex(where: { $0 === tab }) else { return }
        terminals.remove(at: index)
        excluidasMulti.remove(ObjectIdentifier(tab))
        auto { $0.multiExec.leave(tab) }
        if tab.cerrada { olvidar(tab) }
        quitarDeGuardada(tab)
        if panelDividido, terminalesVisibles.contains(where: { $0 === tab }) {
            sacarDeVista(tab)
        } else if selected !== tab {
            select(selected)
        } else {
            select(terminals.isEmpty ? nil : terminals[min(index, terminals.count - 1)])
        }
    }

    /// Lo que la ventana guardaba de una pestaña que se ha cerrado.
    private func olvidar(_ tab: PestanaTerminal) {
        tecleadas[ObjectIdentifier(tab)] = nil
        cerrarLateralSFTP(tab)
        actualizarMultiExec()
    }

    /// Las teclas de un terminal, esté en la ventana principal o en la suya.
    private func escuchar(_ vista: VistaTerminal, _ tab: @escaping () -> PestanaTerminal?) {
        vincularRegistro(vista, tab: tab)
        vista.alTeclear = { [weak self] texto in
            if let self, let tab = tab() { emitirTecleo(texto, a: tab) }
        }
        vista.surface.keyDown.addHandler { [weak self] _, args in
            guard let self, let args, let tab = tab(), let teclas = keySequence(args.key.rawValue, tab: tab) else { return }
            args.handled = true
            emitirTecleo(teclas, a: tab)
        }
        vista.surface.characterReceived.addHandler { [weak self] _, args in
            guard let self, let args, let tab = tab() else { return }
            let texto = String(args.character)
            guard texto.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else { return }
            args.handled = true
            emitirTecleo(texto, a: tab)
        }
    }

    /// Los atajos de su pestaña en una ventana suelta: los demás son de la principal.
    private func atajoSuelto(_ tecla: Int32, _ suelta: VentanaPestana) -> Bool {
        guard !suelta.pregunta.abierta, GetKeyState(Int32(VK_CONTROL)) < 0, GetKeyState(Int32(VK_MENU)) >= 0 else { return false }
        let mayus = GetKeyState(Int32(VK_SHIFT)) < 0
        switch tecla {
        case 67: return suelta.vista.copiarSeleccion() || mayus
        case 86 where mayus: if let texto = pasteboardText(), !texto.isEmpty { pegar(texto, en: suelta.session) }
        case 82 where mayus: reconectar(suelta.session)
        case 87 where mayus: cerrarPestana(suelta.session)
        case 190: cortarTodo()
        default: return false
        }
        return true
    }

    func detach(_ tab: PestanaTerminal) {
        let id = ObjectIdentifier(tab)
        guard terminals.contains(where: { $0 === tab }) else { return }
        // (una hoja abierta —pegado, rellenar un botón, macros— escribe en la pestaña elegida: no se le cambia debajo)
        if let motivo = modal ? L("✗ Cierra antes lo que tienes abierto en esta ventana para mover la pestaña")
            : auto({ $0.moveBlocker(tab) }) {
            estado = motivo
            return
        }
        let window = Window()
        let vista = VistaTerminal(id: "PantallaTerminalSeparada")
        vista.registroEnLaVista = true            // (esta ventana no tiene barra de estado)
        let titulo = EstiloMac.letra(self.titulo(tab), tamano: 12, peso: 600)
        let detached = VentanaPestana(window: window, vista: vista, session: tab, titulo: titulo)
        // (como la principal: la barra de título es la de la app, con «Devolver pestaña», el nombre, la zona para
        //  arrastrar la ventana y el sitio de los botones de Windows; no la blanca de Windows)
        window.extendsContentIntoTitleBar = true
        let root = detached.barra
        root.height = 40
        root.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 2)
        for ancho in [GridLength(value: 1, gridUnitType: .auto), GridLength(value: 1, gridUnitType: .auto),
                      GridLength(value: 1, gridUnitType: .star), GridLength(value: 140, gridUnitType: .pixel)] {
            let columna = ColumnDefinition()
            columna.width = ancho
            root.columnDefinitions.append(columna)
        }
        Grid.setColumn(titulo, 1)
        let arrastre = Grid()
        arrastre.background = estilo.transparente
        Grid.setColumn(arrastre, 2)
        let volver = detached.volver
        volver.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        volver.cornerRadius = EstiloMac.radio(5)
        volver.margin = Thickness(left: 8, top: 4, right: 10, bottom: 4)
        volver.verticalAlignment = .center
        AutomationProperties.setAutomationId(volver, "DevolverPestana")
        volver.click.addHandler { [weak self] _, _ in self?.returnToMain(id) }
        root.children.append(volver)
        root.children.append(titulo)
        root.children.append(arrastre)
        try? window.setTitleBar(arrastre)
        let grid = detached.contenido
        // (como en un panel: la barra de la consola sftp y, encima del terminal, el explorador de una pestaña SFTP/FTP)
        for alto in [GridUnitType.auto, .auto, .star] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            grid.rowDefinitions.append(fila)
        }
        Grid.setRow(vista.surface, 2)
        grid.children.append(root)
        grid.children.append(vista.surface)
        detached.huecos.anadir(a: grid, fila: 1)
        Grid.setRow(detached.aviso.view, 2)
        grid.children.append(detached.aviso.view)
        detached.pregunta.montar(en: grid, filas: 3)
        detached.pregunta.alCerrar = { [weak vista] in _ = try? vista?.surface.focus(.programmatic) }
        window.title = "Terminal NetDeck · " + self.titulo(tab)
        window.content = grid

        escuchar(vista) { [weak tab] in tab }
        conectarAviso(detached.aviso) { [weak tab] in tab }
        vista.alDesplazar = { [weak self] in
            if let detached = self?.ventanasPestana[id] { self?.renderDetached(detached) }
        }
        vista.alActivar = { [weak vista] in _ = try? vista?.surface.focus(.programmatic) }
        vista.alClicDerecho = { [weak self, weak vista, weak tab] punto in
            guard let self, let vista, let tab else { return false }
            let copiado = pasteboardText() ?? ""
            if pegaElClicDerecho {
                if !copiado.isEmpty { pegar(copiado, en: tab) }
                return true
            }
            MenuTerminal.mostrar(en: vista.surface, punto: punto, haySeleccion: vista.tieneSeleccion, .init(
                hayTexto: !copiado.isEmpty, copiar: { [weak vista] in _ = vista?.copiarSeleccion() },
                pegar: { [weak self, weak tab] in if let tab { self?.pegar(copiado, en: tab) } },
                seleccionarTodo: { [weak vista] in vista?.seleccionarTodo() }, buscar: nil))
            return true
        }
        vista.surface.sizeChanged.addHandler { [weak self] _, _ in
            if let detached = self?.ventanasPestana[id] { self?.resizeDetached(detached) }
        }
        grid.previewKeyDown.addHandler { [weak self] _, args in
            guard let self, let args, let suelta = ventanasPestana[id], atajoSuelto(args.key.rawValue, suelta) else { return }
            args.handled = true
        }
        window.closed.addHandler { [weak self] _, _ in
            guard let self, let tab = ventanasPestana.removeValue(forKey: id)?.session else { return }
            tab.close()
            olvidar(tab)
            guardarPestanas()
        }
        vigilarCierreSuelta(window, id)
        ventanasPestana[id] = detached
        styleDetached(detached)
        renderDetached(detached)
        do {
            try window.activate()
            if let guardia = guardiaSuelta.removeValue(forKey: id),
               let hwnd = VentanaWin32.suelta(titulo: window.title) {
                VentanaWin32.vigilarCierre(hwnd, puedeCerrar: guardia)
            }
            removeFromMain(tab)
            tab.explorador?.aplicarEstilo()
            mostrarExploradores()
            pintarAvisosClave()
            _ = try? vista.surface.focus(.programmatic)
        } catch {
            ventanasPestana[id] = nil
            estado = error.localizedDescription
        }
    }

    /// Ajustes → Terminal → «Pegar con clic derecho» (como PuTTY o SecureCRT). Con Ctrl o Alt, el menú, como sin él.
    private var pegaElClicDerecho: Bool {
        settings.pegarClicDerecho && GetKeyState(Int32(VK_CONTROL)) >= 0 && GetKeyState(Int32(VK_MENU)) >= 0
    }

    private func returnToMain(_ id: ObjectIdentifier) {
        guard !modal else {
            estado = L("✗ La otra ventana tiene algo abierto (pegado, Ajustes…): ciérralo antes de llevarle la pestaña")
            return
        }
        guard let detached = ventanasPestana.removeValue(forKey: id) else { return }
        let tab = detached.session
        detached.pregunta.abandonar()
        terminals.append(tab)
        if multiActivo, tab.route.acceptsMultiExec {
            excluidasMulti.insert(id)
            estado = L("«\(titulo(tab))» queda fuera de MultiExec en esta ventana: inclúyela con clic derecho si quieres")
        }
        detached.huecos.colocar([])                             // (el explorador vuelve a la ventana con la pestaña)
        tab.explorador?.aplicarEstilo()
        try? detached.window.close()
        try? window?.activate()
        select(tab)
    }

    private func styleDetached(_ detached: VentanaPestana) {
        let e = estilo
        if let barra = detached.window.appWindow?.titleBar {
            let fondo = EstiloMac.color(e.tema.bar)
            barra.backgroundColor = fondo
            barra.inactiveBackgroundColor = fondo
            barra.foregroundColor = EstiloMac.color(e.tema.text)
            barra.inactiveForegroundColor = EstiloMac.color(e.tema.dim)
            barra.buttonBackgroundColor = Color(a: 0, r: 0, g: 0, b: 0)       // (sobre la barra de la app, como en la principal)
            barra.buttonInactiveBackgroundColor = Color(a: 0, r: 0, g: 0, b: 0)
            barra.buttonForegroundColor = EstiloMac.color(e.tema.text)
            barra.buttonInactiveForegroundColor = EstiloMac.color(e.tema.dim)
            barra.buttonHoverBackgroundColor = EstiloMac.color(e.tema.panel)
        }
        detached.barra.background = e.barra
        detached.barra.borderBrush = e.pestana
        detached.titulo.foreground = e.texto
        let volver = detached.volver
        volver.content = EstiloMac.letra(L("Devolver pestaña"), tamano: 12, peso: 500, color: e.texto)
        volver.background = e.panel(alfa: 0.6)
        volver.borderBrush = e.acento(alfa: 0.6)
        EstiloMac.conservarColores(volver, encima: e.acento(alfa: 0.18), pulsado: e.acento(alfa: 0.3), borde: e.acento(alfa: 0.6))
        // (claro u oscuro y los controles con los colores del tema, como en la principal: si no, el explorador sale con
        //  los de Windows y «Filtrar» no se lee)
        detached.contenido.background = e.fondo
        detached.contenido.requestedTheme = ElementTheme(rawValue: e.tema.isLight ? 1 : 2)
        if let recursos = detached.contenido.resources { e.vestirControles(recursos) }
        detached.vista.invalidate()
        detached.vista.estiloRegistro = estilo
        vestirTerminal(detached.vista, detached.session)
    }

    private func renderDetached(_ detached: VentanaPestana) {
        detached.vista.render(detached.session, palette: detached.session.paletaPantalla ?? paletaBase,
                              cursorActive: true, brush: brush)
    }

    func resizeDetached(_ detached: VentanaPestana) {
        let vista = detached.vista
        guard vista.surface.actualWidth > 22, vista.surface.actualHeight > 16 else { return }
        detached.session.resize(cols: vista.columnas, rows: vista.filas)
        renderDetached(detached)
    }

    enum DisposicionTerminal: String, CaseIterable {
        case side2, stack2, cols3, onePlusTwo, grid4, grid

        var titulo: String {
            switch self {
            case .side2: L("2 lado a lado")
            case .stack2: L("2 arriba y abajo")
            case .cols3: L("3 columnas")
            case .onePlusTwo: L("1 + 2")
            case .grid4: L("4 (2 × 2)")
            case .grid: L("Todas (cuadrícula)")
            }
        }

        var capacidad: Int {
            switch self {
            case .side2, .stack2: 2
            case .cols3, .onePlusTwo: 3
            case .grid4: 4
            case .grid: .max
            }
        }
    }

    /// Está en la vista dividida, se vea ahora o no.
    func enLaVista(_ tab: PestanaTerminal) -> Bool {
        (panelDividido ? terminalesVisibles.compactMap { $0 } : vistaGuardada?.paneles ?? []).contains { $0 === tab }
    }

    /// «Volver a pestañas sueltas»: se olvida la vista.
    func soltarVista() {
        vistaGuardada = nil
        vistaIndividual(selected)
    }

    func alternarExcluida(_ tab: PestanaTerminal) {
        let id = ObjectIdentifier(tab)
        if !excluidasMulti.insert(id).inserted { excluidasMulti.remove(id) }
        actualizarMultiExec()
        construirPestanas()
    }

    func dividirEn(_ modo: DisposicionTerminal) {
        if terminals.isEmpty { open(.local()) }
        guard let selected else { return }
        pesosDivision = [:]
        mostrarDivision([selected] + terminals.filter { $0 !== selected }, modo: modo, activa: selected, forzar: true)
    }

    func mostrarDivision(_ tabs: [PestanaTerminal], modo: DisposicionTerminal, activa: PestanaTerminal,
                                 forzar: Bool = false) {
        terminalesVisibles = tabs.prefix(modo.capacidad).map(Optional.some)
        while terminalesVisibles.count < (modo == .grid ? 1 : modo.capacidad) { terminalesVisibles.append(nil) }
        panelActivo = terminalesVisibles.firstIndex(where: { $0 === activa }) ?? 0
        modoDivision = modo
        vistaGuardada = nil
        updateSplitLayout(forzar: forzar)
        showPanel(nil)
        select(terminalEn(panelActivo))
    }

    private func vistaIndividual(_ tab: PestanaTerminal?) {
        terminalesVisibles = [tab]
        panelActivo = 0
        modoDivision = nil
        updateSplitLayout()
        select(tab)
    }

    func añadirAVista(_ tab: PestanaTerminal) {
        let modo = modoDivision ?? vistaGuardada?.modo ?? .side2
        let otras = (vistaGuardada?.paneles ?? terminalesVisibles.compactMap { $0 }).filter { $0 !== tab }
        let paneles = otras + [tab]
        mostrarDivision(paneles, modo: paneles.count > modo.capacidad
                        ? (paneles.count <= 4 ? .grid4 : .grid) : modo, activa: tab)
    }

    private func sacarDeVista(_ tab: PestanaTerminal) {
        guard let modo = modoDivision else { return }
        let otras = terminalesVisibles.compactMap { $0 }.filter { $0 !== tab }
        if let primera = otras.first {
            mostrarDivision(otras, modo: modo, activa: otras.first { $0 === selected } ?? primera)
        } else {
            vistaIndividual(terminals.first)
        }
    }

    func cambiarVistaDividida(_ tab: PestanaTerminal) {
        if !enLaVista(tab) {
            añadirAVista(tab)
        } else if panelDividido {
            sacarDeVista(tab)
        } else {
            quitarDeGuardada(tab)
            construirPestanas()
        }
    }

    /// Fuera de la vista que está guardada en «VISTA» (sin nadie, se olvida).
    private func quitarDeGuardada(_ tab: PestanaTerminal) {
        guard let guardada = vistaGuardada else { return }
        let paneles = guardada.paneles.filter { $0 !== tab }
        vistaGuardada = paneles.isEmpty ? nil : (guardada.modo, paneles)
    }

    private func toggleSplit() {
        if panelDividido {
            soltarVista()
        } else if let guardada = vistaGuardada, let primera = guardada.paneles.first {
            mostrarDivision(guardada.paneles, modo: guardada.modo,
                            activa: guardada.paneles.first { $0 === selected } ?? primera)
        } else {
            dividirEn(.side2)
        }
    }

    private func terminalEn(_ index: Int) -> PestanaTerminal? {
        terminalesVisibles.indices.contains(index) ? terminalesVisibles[index] : nil
    }

    private func crearPanelTerminal(_ index: Int) {
        let vista = VistaTerminal(id: index == 0 ? "PantallaTerminal" : "PantallaTerminal\(index + 1)")
        vista.estiloRegistro = estilo
        vistas.append(vista)
        let cabecera = Grid()
        cabecera.height = 24
        let contenido = Grid()
        // (cabecera, la barra de la consola sftp y el terminal; en una pestaña SFTP/FTP, el explorador va encima de él)
        for tipo: GridUnitType in [.auto, .auto, .star] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: tipo)
            contenido.rowDefinitions.append(fila)
        }
        contenido.children.append(cabecera)
        Grid.setRow(vista.surface, 2)
        contenido.children.append(vista.surface)
        huecosExplorador.anadir(a: contenido, fila: 1)
        let aviso = AvisoClave()
        avisosClave.append(aviso)
        conectarAviso(aviso) { [weak self] in self?.terminalEn(index) }
        Grid.setRow(aviso.view, 2)
        contenido.children.append(aviso.view)
        let borde = Border()
        borde.child = contenido
        marcosTerminal.append(borde)
        // (el halo del panel activo, por fuera del borde de 1 px de la vista dividida)
        halosPaneles.append(Halo(en: contenido, fuera: 1, filas: 3))
        cabecerasTerminal.append(cabecera)
        let libre = Grid()
        libre.visibility = .collapsed
        Grid.setRowSpan(libre, 3)
        contenido.children.append(libre)
        panelesLibres.append(libre)
        let surface = vista.surface
        vista.alDesplazar = { [weak self] in self?.render(index) }
        escuchar(vista) { [weak self] in self?.terminalEn(index) }
        vista.alActivar = { [weak self] in
            guard let self, let tab = self.terminalEn(index) else { return }
            if index != self.panelActivo { self.select(tab, focus: false) }
            self.focusTerminal()
        }
        // (al pulsar, desde `SeleccionTerminal`: el gesto `rightTapped` a veces no llegaba y el pegado «se desactivaba solo»)
        vista.alClicDerecho = { [weak self, weak vista] punto in
            guard let self, let vista, let tab = self.terminalEn(index) else { return false }
            if tab !== self.selected { self.select(tab) }
            if self.pegaElClicDerecho {
                self.safePaste()
            } else {
                self.menuTerminal(vista, en: punto)
            }
            return true
        }
        surface.gotFocus.addHandler { [weak self] _, _ in
            guard let self, index != self.panelActivo, let tab = self.terminalEn(index) else { return }
            self.select(tab, focus: false)
        }
        surface.sizeChanged.addHandler { [weak self] _, _ in self?.resize(index) }
    }

    private func menuTerminal(_ vista: VistaTerminal, en punto: Point) {
        MenuTerminal.mostrar(en: vista.surface, punto: punto, haySeleccion: vista.tieneSeleccion, .init(
            hayTexto: !(pasteboardText() ?? "").isEmpty,
            copiar: { [weak vista] in _ = vista?.copiarSeleccion() },
            pegar: { [weak self] in self?.safePaste() },
            seleccionarTodo: { [weak vista] in vista?.seleccionarTodo() },
            buscar: { [weak self] in self?.showTerminalSearch() }))
    }

    private func updateSplitLayout(forzar: Bool = false) {
        defer { actualizarIconosActivos() }
        let cantidad = terminalesVisibles.count
        guard forzar || panelesMostrados != cantidad || disposicionMostrada != modoDivision else { return }
        panelesMostrados = cantidad
        disposicionMostrada = modoDivision
        while vistas.count < cantidad { crearPanelTerminal(vistas.count) }
        for fila in filasTerminal { fila.children.clear() }
        filasTerminal.removeAll()
        separadoresTerminal.removeAll()
        terminalGrid.children.clear()
        terminalGrid.rowDefinitions.clear()
        terminalGrid.columnDefinitions.clear()

        let paneles = Array(marcosTerminal.prefix(cantidad))
        switch modoDivision {
        case .onePlusTwo:
            let derecha = Grid()
            filasTerminal.append(derecha)
            distribuirPaneles(Array(paneles.dropFirst()), en: derecha, vertical: true, clave: "right")
            let mitad = Border()
            mitad.child = derecha
            distribuirPaneles([paneles[0], mitad], en: terminalGrid, vertical: false, clave: "root")
        case .grid4, .grid:
            let columnas = modoDivision == .grid4 ? 2 : Int(ceil(sqrt(Double(cantidad))))
            let filas = stride(from: 0, to: cantidad, by: columnas).map { inicio in
                let fila = Grid()
                filasTerminal.append(fila)
                distribuirPaneles(Array(paneles[inicio..<min(inicio + columnas, cantidad)]), en: fila,
                                   vertical: false, clave: "row-\(inicio / columnas)")
                let borde = Border()
                borde.child = fila
                return borde
            }
            distribuirPaneles(filas, en: terminalGrid, vertical: true, clave: "root")
        default:
            distribuirPaneles(paneles, en: terminalGrid, vertical: modoDivision == .stack2, clave: "root")
        }
        actualizarCabecerasDivision()
    }

    private func distribuirPaneles(_ paneles: [Border], en grid: Grid, vertical: Bool, clave: String) {
        let cantidad = paneles.count
        let pesos = Workspace.weights(pesosDivision[clave], count: cantidad)
        var aplicar: [(Double) -> Void] = []
        for (i, panel) in paneles.enumerated() {
            panel.margin = Thickness(left: vertical || i == 0 ? 0 : 6, top: vertical && i != 0 ? 6 : 0, right: 0, bottom: 0)
            let medida = GridLength(value: pesos[i], gridUnitType: .star)
            if vertical {
                let fila = RowDefinition()
                fila.height = medida
                grid.rowDefinitions.append(fila)
                aplicar.append { fila.height = GridLength(value: $0, gridUnitType: .star) }
            } else {
                let columna = ColumnDefinition()
                columna.width = medida
                grid.columnDefinitions.append(columna)
                aplicar.append { columna.width = GridLength(value: $0, gridUnitType: .star) }
            }
            Grid.setRow(panel, vertical ? Int32(i) : 0)
            Grid.setColumn(panel, vertical ? 0 : Int32(i))
            grid.children.append(panel)
        }
        for i in paneles.indices.dropFirst() {
            let borde = Border()
            borde.background = estilo.panel
            if vertical {
                borde.verticalAlignment = .top
                borde.height = 6
            } else {
                borde.horizontalAlignment = .left
                borde.width = 6
            }
            separadoresTerminal.append(borde)
            Grid.setRow(borde, vertical ? Int32(i) : 0)
            Grid.setColumn(borde, vertical ? 0 : Int32(i))
            ToolTipService.setToolTip(borde, L("Separador de paneles"))
            AutomationProperties.setName(borde, L("Separador de paneles"))
            grid.children.append(borde)
            var inicio: (coord: Double, pesos: [Double])?
            borde.pointerPressed.addHandler { [weak self, weak grid] sender, args in
                guard let self, let grid, let borde = sender as? Border, let args,
                      let p = try? args.getCurrentPoint(grid), p.properties.isLeftButtonPressed else { return }
                inicio = (Double(vertical ? p.position.y : p.position.x),
                          Workspace.weights(pesosDivision[clave], count: cantidad))
                borde.background = estilo.acento
                _ = try? borde.capturePointer(args.pointer)
                args.handled = true
            }
            borde.pointerMoved.addHandler { [weak self, weak grid] _, args in
                guard let self, let grid, let inicio, let args, let p = try? args.getCurrentPoint(grid) else { return }
                let longitud = max(1, (vertical ? grid.actualHeight : grid.actualWidth) - Double(cantidad - 1) * 6)
                let d = (Double(vertical ? p.position.y : p.position.x) - inicio.coord) / longitud
                let par = inicio.pesos[i - 1] + inicio.pesos[i]
                let minimo = min(0.12, par / 3)
                var ajuste = inicio.pesos
                ajuste[i - 1] = min(max(ajuste[i - 1] + d, minimo), par - minimo)
                ajuste[i] = par - ajuste[i - 1]
                pesosDivision[clave] = ajuste
                aplicar[i - 1](ajuste[i - 1])
                aplicar[i](ajuste[i])
                args.handled = true
            }
            borde.pointerReleased.addHandler { [weak self] sender, args in
                guard inicio != nil, let borde = sender as? Border, let args else { return }
                inicio = nil
                borde.background = self?.estilo.panel
                try? borde.releasePointerCapture(args.pointer)
                args.handled = true
            }
            borde.pointerCaptureLost.addHandler { [weak self] sender, _ in
                inicio = nil
                (sender as? Border)?.background = self?.estilo.panel
            }
        }
    }

    func actualizarCabecerasDivision() {
        let e = estilo
        defer { pintarAvisosClave() }
        pintoresPanel = []
        for separador in separadoresTerminal { separador.background = e.panel }
        for index in terminalesVisibles.indices where cabecerasTerminal.indices.contains(index) {
            let cabecera = cabecerasTerminal[index]
            let borde = marcosTerminal[index]
            let superficie = vistas[index].surface
            cabecera.children.clear()
            cabecera.columnDefinitions.clear()
            cabecera.visibility = panelDividido && terminalEn(index) != nil ? .visible : .collapsed
            panelesLibres[index].children.clear()
            panelesLibres[index].visibility = .collapsed
            borde.borderThickness = panelDividido ? Thickness(left: 1, top: 1, right: 1, bottom: 1) : Thickness()
            e.halo(para: halosPaneles[index], color: e.acento.color, opacidad: 0.35, radio: 6, encendido: false)
            guard panelDividido else { superficie.visibility = .visible; continue }
            guard let tab = terminalEn(index) else {
                borde.borderThickness = Thickness()
                superficie.visibility = .collapsed
                panelesLibres[index].children.append(panelLibre())
                panelesLibres[index].visibility = .visible
                continue
            }
            superficie.visibility = .visible
            let activo = index == panelActivo
            borde.borderThickness = Thickness(left: activo ? 2 : 1, top: activo ? 2 : 1, right: activo ? 2 : 1, bottom: activo ? 2 : 1)
            cabecera.background = activo ? e.pestana : e.panel(alfa: 0.8)
            cabecera.contextFlyout = menuDePestana(tab)
            let color = activo ? e.sobrePestana : e.texto
            let fijo = activo ? e.transparente : nil                   // (el color lo pone la cabecera)
            let selector = Button()
            e.plano(selector, fijo: fijo)
            selector.height = 24
            selector.padding = Thickness(left: 9, top: 0, right: 4, bottom: 0)
            let etiqueta = filaLateral(columnas: [.auto, .auto, .star])
            let punto = EstiloMac.letra("●", tamano: 9)
            punto.margin = Thickness(left: 0, top: 0, right: 7, bottom: 0)
            let nombre = EstiloMac.letra(titulo(tab), tamano: 11.5, peso: 700, color: color)
            let equipo = EstiloMac.letra("", tamano: 11, color: activo ? e.sobrePestana : e.apagado)
            equipo.margin = Thickness(left: 7, top: 0, right: 0, bottom: 0)
            equipo.textTrimming = .characterEllipsis
            colocar([punto, nombre, equipo], en: etiqueta)
            selector.content = etiqueta
            selector.click.addHandler { [weak self, weak tab] _, _ in
                if let tab { self?.select(tab) }
            }
            let marca = Button()
            e.plano(marca)
            marca.click.addHandler { [weak self, weak tab] _, _ in
                guard let self, let tab else { return }
                alternarExcluida(tab)
                focusTerminal()
            }
            var elementos: [FrameworkElement] = [selector, marca]
            let pintar = { [weak self, weak tab] in
                guard let self, let tab else { return }
                let multi = multiActivo && tab.route.acceptsMultiExec && !tab.closed
                let excluida = excluidasMulti.contains(ObjectIdentifier(tab))
                let filo = multi && !excluida ? e.aviso : (activo ? e.acento : e.panel)
                borde.borderBrush = filo
                // (el halo del Mac en el activo: el color del borde al 35 %, radio 6)
                e.halo(para: halosPaneles[index], color: filo.color, opacidad: 0.35, radio: 6, esquinas: 0, encendido: activo)
                punto.foreground = EstiloMac.pincel(tab.estadoPestana().color(e.tema))
                nombre.text = titulo(tab)
                equipo.text = tab.place.device.flatMap { $0 == nombre.text ? nil : "› \($0)" } ?? ""
                marca.visibility = multi ? .visible : .collapsed
                marca.content = e.etiqueta(excluida ? L("EXCLUIDA") : L("⧉ MULTIEXEC"),
                                           excluida ? e.tema.dim : e.tema.warning, tamano: 9, alfa: 0.7)
            }
            pintar()
            pintoresPanel.append(pintar)
            let acciones: [(String, String, (NetDeckWindows, PestanaTerminal) -> Void)] = [
                (Glifo.agrandar, L("Ver sola (la vista sigue en «⊞ VISTA»)"), { app, tab in
                    if let modo = app.modoDivision { app.vistaGuardada = (modo, app.terminalesVisibles.compactMap { $0 }) }
                    app.vistaIndividual(tab)
                }),
                (Glifo.quitar, L("Sacar de la vista (sigue abierta en su pestaña)"), { $0.sacarDeVista($1) }),
                (Glifo.cerrar, L("Cerrar esta sesión"), { app, tab in
                    app.cerrarPestana(tab)
                }),
            ]
            for (glifo, ayuda, accion) in acciones {
                let b = Button()
                e.plano(b, fijo: fijo)
                b.height = 24
                b.width = 23
                b.padding = Thickness()
                b.horizontalContentAlignment = .center
                b.content = EstiloMac.icono(glifo, tamano: 10, color: color)
                ToolTipService.setToolTip(b, ayuda)
                AutomationProperties.setName(b, ayuda)
                b.click.addHandler { [weak self, weak tab] _, _ in
                    if let self, let tab { accion(self, tab) }
                }
                elementos.append(b)
            }
            for i in elementos.indices {
                let columna = ColumnDefinition()
                columna.width = GridLength(value: 1, gridUnitType: i == 0 ? .star : .auto)
                cabecera.columnDefinitions.append(columna)
            }
            colocar(elementos, en: cabecera)
        }
        mostrarExploradores()
    }

    private let brushTransparente = SolidColorBrush(Color(a: 0, r: 0, g: 0, b: 0))

    func render() {
        for index in terminalesVisibles.indices { render(index) }
    }

    private func render(_ index: Int) {
        marcaEstado.marcar(selected?.archivoRegistro)
        guard terminalesVisibles.indices.contains(index) else { return }
        let tab = terminalEn(index)
        vestirTerminal(vistas[index], tab)
        vistas[index].render(tab, palette: tab?.paletaPantalla ?? paleta ?? paletaBase,
                             cursorActive: index == panelActivo, brush: brush)
    }

    /// El teclado, al terminal activo: el único camino de «abrir o elegir pestaña ⇒ foco en ella» (`select`, cerrar un
    /// panel, el menú «+»). Se repite en la vuelta siguiente porque un Flyout o MenuFlyout devuelve el foco a lo que lo
    /// tenía antes (el botón «+», la fila de la barra lateral) al terminar de cerrarse, después de nuestro manejador del
    /// clic. Con un panel abierto no se
    /// repite: el foco es de sus campos.
    // no verificado en Windows
    func focusTerminal() {
        // (con una hoja o el asistente delante, el teclado es suyo)
        if hayEmergente { return (subhoja.abierta ? subhoja : tarjeta).recuperarFoco() }
        if hayAsistente { return MainActor.assumeIsolated { asistente.enfocar() } }
        if selected == nil { return portada.enfocar() }
        guard vistas.indices.contains(panelActivo) else { return }
        _ = try? vistas[panelActivo].surface.focus(.programmatic)
        _ = try? window?.dispatcherQueue?.tryEnqueue { [weak self] in
            // (ni con la barra de buscar recién abierta: lo que se escriba en ella no puede ir al equipo)
            guard let self, !hayEmergente, !hayAsistente, selected?.barraBuscar?.tieneTeclado != true,
                  vistas.indices.contains(panelActivo) else { return }
            _ = try? vistas[panelActivo].surface.focus(.programmatic)
        }
    }

    private func resize() {
        for index in terminalesVisibles.indices { resize(index) }
    }

    func resize(_ index: Int) {
        let surface = vistas[index].surface
        guard let tab = terminalEn(index), surface.actualWidth > 20, surface.actualHeight > 16 else { return }
        vestirTerminal(vistas[index], tab)
        let cols = vistas[index].columnas
        let rows = vistas[index].filas
        tab.resize(cols: cols, rows: rows)
        render(index)
    }

    private func keySequence(_ key: Int32, tab: PestanaTerminal) -> String? {
        if GetKeyState(Int32(VK_CONTROL)) < 0, GetKeyState(Int32(VK_MENU)) >= 0, (65...90).contains(key),
           let scalar = UnicodeScalar(Int(key - 64)) {
            return String(scalar)
        }
        let arrowPrefix = tab.terminal.applicationCursor ? "\u{1b}O" : "\u{1b}["
        switch key {
        case 8: return tab.perfil.backspaceSendsCtrlH == true ? "\u{8}" : "\u{7f}"
        case 9: return "\t"
        case 13: return "\r"
        case 27: return "\u{1b}"
        case 33: return "\u{1b}[5~"
        case 34: return "\u{1b}[6~"
        case 35: return arrowPrefix + "F"
        case 36: return arrowPrefix + "H"
        case 37: return arrowPrefix + "D"
        case 38: return arrowPrefix + "A"
        case 39: return arrowPrefix + "C"
        case 40: return arrowPrefix + "B"
        case 46: return "\u{1b}[3~"
        case 112...123:
            let index = Int(key) - 112
            let shift = GetKeyState(Int32(VK_SHIFT)) < 0
            let alt = GetKeyState(Int32(VK_MENU)) < 0
            let ctrl = GetKeyState(Int32(VK_CONTROL)) < 0
            let modifier = 1 + (shift ? 1 : 0) + (alt ? 2 : 0) + (ctrl ? 4 : 0)
            if index < 4 {
                let suffix = ["P", "Q", "R", "S"][index]
                return modifier == 1 ? "\u{1b}O\(suffix)" : "\u{1b}[1;\(modifier)\(suffix)"
            }
            let code = [15, 17, 18, 19, 20, 21, 23, 24][index - 4]
            return modifier == 1 ? "\u{1b}[\(code)~" : "\u{1b}[\(code);\(modifier)~"
        default: return nil
        }
    }
}
