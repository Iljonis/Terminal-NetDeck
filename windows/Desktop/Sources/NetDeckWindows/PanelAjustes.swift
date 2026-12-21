import Foundation
import NetDeckCore
import WinUI

/// Ajustes que se guardan en UserDefaults (ndFuente, ndTamano, ndTemaNombre…). Los mismos que los del Mac que tienen
/// sentido en Windows; los nombres de las claves, los de siempre.
struct AjustesTerminal: Equatable {
    static var fuentes: [String] {
        var vistas = Set<String>()
        return (["Cascadia Code", "Cascadia Mono", "Consolas"] + TemasTerminal.disponibles().flatMap(\.fonts))
            .filter { vistas.insert($0).inserted }.sorted()
    }
    /// Valores antiguos (en castellano); ya no se eligen: la apariencia la decide el tema, como en el Mac.
    static let temas = ["Sistema (Mica)", "Claro", "Oscuro"]
    static let tamanos = 8...36
    static let posiciones = ["arriba", "abajo", "oculta"]
    /// Resaltado encendido: la misma clave que el Mac.
    static let claveResaltado = "highlightEnabled"

    var fuente = "Consolas"
    /// El tamaño con el que se dibuja; con `tamanoAuto`, el del tema (lo pone `conTamanoDelTema`).
    var tamano = 13
    var tamanoAuto = true
    var tema = "Sistema (Mica)"
    /// Id del tema (los de NetDeckCore); vacio = sin tema. Clave ndTemaNombre. Sin nada guardado, Liquid Glass.
    var temaTerminal = EstiloMac.idPorDefecto
    var temaAuto = false
    var temaClaro = "liquid-glass-claro"
    var temaOscuro = EstiloMac.idPorDefecto
    var windowsClaro = false
    var coloresTema: [String: [String: String]] = [:]
    var fuenteInterfaz = ""
    var idTemaActual: String {
        Theme.chosenID(auto: temaAuto, dark: !windowsClaro, fixed: temaTerminal, light: temaClaro, darkID: temaOscuro)
    }

    func temaPersonalizado(_ id: String? = nil) -> Theme? {
        let id = id ?? idTemaActual
        guard let t = TemasTerminal.tema(id: id) else { return nil }
        return ThemeOverrides(coloresTema[id] ?? [:]).apply(to: t)
    }

    func fuenteInterfazActual(tema: Theme) -> String {
        if fuenteInterfaz == "system" { return "Cascadia Mono, Consolas" }
        if !fuenteInterfaz.isEmpty { return fuenteInterfaz }
        return (tema.uiFonts + ["Segoe UI Variable", "Segoe UI"]).joined(separator: ", ")
    }
    var divisionApilada = false
    var interlineado = 1.0
    var filtroActivo = true
    var filtro = ScreenFilter.automatic
    var intensidad = ScreenFilter.defaultIntensity
    var resaltado = true
    var origenResaltado = "auto"
    var coloresResaltadoDelTema = true
    var coloresResaltado: [String: [String: String]] = [:]
    /// Reglas apagadas y de serie quitadas (por su descripción), con las claves del Mac (`HighlightKeys`).
    var reglasApagadas: Set<String> = []
    var reglasDescartadas: Set<String> = []
    var pegarClicDerecho = true
    var scrollback = TerminalHistory.defaultLines
    var copiarAlSeleccionar = true
    var contrasenaAutomatica = true
    var ofrecerGuardar = true
    var modoClaveEquipo = PasswordAutomation.Mode.suggest
    var clavePorDefecto = ""
    var usuarioClavePorDefecto = ""
    var credencialPorDefecto: DefaultCredential? {
        let u = usuarioClavePorDefecto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty, !clavePorDefecto.isEmpty else { return nil }
        return .init(name: clavePorDefecto, user: u)
    }
    var grabarSesiones = true
    var carpetaRegistros = SessionLogger.defaultDirectory.path
    var depuracion = true
    var urlRegistro: URL { URL(fileURLWithPath: AppPaths.expand(carpetaRegistros), isDirectory: true) }
    var revisarPegado = true
    var umbralPegado = PasteReview.defaultThreshold
    var posicionBotones = "arriba"
    var botonesPorGrupos = true
    var listaSesiones = true
    var sesionInicio = ""
    var terminalLocalInicio = true
    var buscarActualizaciones = true
    var enviarIdioma = false
    /// Qué botones de la barra superior están ocultos (el catálogo y su guardado, en el núcleo: `ToolbarLayout`).
    var barra = ToolbarLayout()

    /// Con «Automático», el del tema menos uno (como el Mac: `TerminalFont.size(0, themeSize:)`).
    func conTamanoDelTema() -> AjustesTerminal {
        guard tamanoAuto else { return self }
        var a = self
        let base = (temaPersonalizado() ?? TemasTerminal.tema(id: EstiloMac.idPorDefecto))?.size ?? 14
        a.tamano = min(Self.tamanos.upperBound, max(Self.tamanos.lowerBound, base - 1))
        return a
    }

    /// Los de serie, para la demo (nunca los tuyos), con el tema, el filtro y los iconos ocultos que pida cada caso.
    static func demo() -> AjustesTerminal {
        var a = AjustesTerminal()
        let env = ProcessInfo.processInfo.environment
        if let tema = env["NETDECK_DEMO_TEMA"], !tema.isEmpty { a.temaTerminal = tema }
        if let filtro = env["NETDECK_DEMO_FILTRO"], !filtro.isEmpty { a.filtro = filtro }
        if let ocultos = env["NETDECK_DEMO_OCULTOS"], !ocultos.isEmpty {
            a.barra = ToolbarLayout(stored: ocultos.split(separator: ",").map(String.init))
        }
        return a
    }

    static func cargar(_ defaults: UserDefaults = .standard) -> AjustesTerminal {
        var a = AjustesTerminal()
        func bool(_ clave: String, _ porDefecto: Bool) -> Bool { defaults.object(forKey: clave) as? Bool ?? porDefecto }
        if let f = defaults.string(forKey: "ndFuente"), fuentes.contains(f) { a.fuente = f }
        let t = defaults.integer(forKey: "ndTamano")
        if tamanos.contains(t) { a.tamano = t }
        a.tamanoAuto = bool("ndTamanoAuto", !tamanos.contains(t))
        if let m = defaults.string(forKey: "ndTema"), temas.contains(m) { a.tema = m }
        a.temaTerminal = defaults.string(forKey: TemasTerminal.clave) ?? EstiloMac.idPorDefecto
        a.temaAuto = bool("themeAuto", false)
        a.temaClaro = defaults.string(forKey: "themeLight") ?? a.temaClaro
        a.temaOscuro = defaults.string(forKey: "themeDark") ?? a.temaOscuro
        a.coloresTema = (defaults.dictionary(forKey: "themeOverrides") as? [String: [String: String]]) ?? [:]
        a.fuenteInterfaz = defaults.string(forKey: "uiFontFamily") ?? ""
        a.divisionApilada = defaults.bool(forKey: "ndDivisionApilada")
        let interlineado = defaults.double(forKey: "ndInterlineado")
        if TerminalFont.lineSpacings.contains(interlineado) { a.interlineado = interlineado }
        a.filtroActivo = bool("ndFiltroActivo", true)
        a.filtro = defaults.string(forKey: "ndFiltroTerminal") ?? ScreenFilter.automatic
        if let value = defaults.object(forKey: "ndFiltroIntensidad") as? Double { a.intensidad = ScreenFilter.intensity(value) }
        // (la clave del Mac, «highlightEnabled»; la de antes en Windows, «ndResaltadoTerminal», si aún no la hay)
        a.resaltado = defaults.object(forKey: Self.claveResaltado) as? Bool ?? bool("ndResaltadoTerminal", true)
        a.origenResaltado = defaults.string(forKey: HighlightSource.key) ?? HighlightSource.auto.rawValue
        a.coloresResaltadoDelTema = bool(HighlightKeys.themeColors, true)
        a.coloresResaltado = (defaults.dictionary(forKey: HighlightKeys.colors) as? [String: [String: String]]) ?? [:]
        a.reglasApagadas = Set(defaults.stringArray(forKey: HighlightKeys.disabled) ?? [])
        a.reglasDescartadas = Set(defaults.stringArray(forKey: HighlightKeys.dismissed) ?? [])
        // (copiar al seleccionar y pegar con clic derecho, activados de serie como en PuTTY o SecureCRT: lo que espera
        // quien viene de ellos; quien ya los apagó los sigue teniendo apagados)
        a.pegarClicDerecho = bool("ndPegarClicDerecho", true)
        a.scrollback = TerminalHistory.lines(defaults.object(forKey: TerminalHistory.key))
        a.copiarAlSeleccionar = bool("copyOnSelect", true)
        a.contrasenaAutomatica = bool("sessionAutoPassword", true)
        a.ofrecerGuardar = bool("offerSaveTyped", true)
        a.modoClaveEquipo = defaults.string(forKey: "devicePasswordMode").flatMap(PasswordAutomation.Mode.init(rawValue:)) ?? .suggest
        a.clavePorDefecto = defaults.string(forKey: "defaultCredentialName") ?? ""
        a.usuarioClavePorDefecto = DefaultCredential.initialUser(saved: defaults.string(forKey: "defaultCredentialUser"),
                                                                 name: a.clavePorDefecto)
        a.grabarSesiones = bool("logEnabled", true)
        if ProcessInfo.processInfo.environment["NETDECK_DESKTOP_DEMO"] != "1" {
            a.carpetaRegistros = defaults.string(forKey: "logPath") ?? a.carpetaRegistros
        }
        a.depuracion = bool("debugLog", true)
        a.revisarPegado = bool("ndRevisarPegado", true)
        let umbral = defaults.integer(forKey: "ndUmbralPegado")
        if umbral > 0 { a.umbralPegado = umbral }
        if let p = defaults.string(forKey: "ndPosicionBotones"), posiciones.contains(p) { a.posicionBotones = p }
        a.botonesPorGrupos = bool("ndBotonesPorGrupos", true)
        a.listaSesiones = bool("ndListaSesiones", true)
        a.sesionInicio = defaults.string(forKey: "ndSesionInicio") ?? ""
        a.terminalLocalInicio = bool("ndTerminalLocalInicio", true)
        a.buscarActualizaciones = bool("ndBuscarActualizaciones", true)
        a.enviarIdioma = bool("ndEnviarIdioma", false)
        a.barra = ToolbarLayout(stored: defaults.stringArray(forKey: ToolbarLayout.storageKey))
        return a.conTamanoDelTema()
    }

    func guardar(_ defaults: UserDefaults = .standard) {
        defaults.set(fuente, forKey: "ndFuente")
        defaults.set(tamano, forKey: "ndTamano")
        defaults.set(tamanoAuto, forKey: "ndTamanoAuto")
        defaults.set(tema, forKey: "ndTema")
        defaults.set(temaTerminal, forKey: TemasTerminal.clave)
        defaults.set(temaAuto, forKey: "themeAuto")
        defaults.set(temaClaro, forKey: "themeLight")
        defaults.set(temaOscuro, forKey: "themeDark")
        defaults.set(coloresTema, forKey: "themeOverrides")
        defaults.set(fuenteInterfaz, forKey: "uiFontFamily")
        defaults.set(divisionApilada, forKey: "ndDivisionApilada")
        defaults.set(interlineado, forKey: "ndInterlineado")
        defaults.set(filtroActivo, forKey: "ndFiltroActivo")
        defaults.set(filtro, forKey: "ndFiltroTerminal")
        defaults.set(intensidad, forKey: "ndFiltroIntensidad")
        defaults.set(resaltado, forKey: Self.claveResaltado)
        defaults.removeObject(forKey: "ndResaltadoTerminal")
        defaults.set(origenResaltado, forKey: HighlightSource.key)
        defaults.set(coloresResaltadoDelTema, forKey: HighlightKeys.themeColors)
        defaults.set(coloresResaltado, forKey: HighlightKeys.colors)
        defaults.set(Array(reglasApagadas), forKey: HighlightKeys.disabled)
        defaults.set(Array(reglasDescartadas), forKey: HighlightKeys.dismissed)
        defaults.set(pegarClicDerecho, forKey: "ndPegarClicDerecho")
        defaults.set(scrollback, forKey: TerminalHistory.key)
        defaults.set(copiarAlSeleccionar, forKey: "copyOnSelect")
        defaults.set(contrasenaAutomatica, forKey: "sessionAutoPassword")
        defaults.set(ofrecerGuardar, forKey: "offerSaveTyped")
        defaults.set(modoClaveEquipo.rawValue, forKey: "devicePasswordMode")
        defaults.set(clavePorDefecto, forKey: "defaultCredentialName")
        defaults.set(usuarioClavePorDefecto, forKey: "defaultCredentialUser")
        defaults.set(grabarSesiones, forKey: "logEnabled")
        defaults.set(carpetaRegistros, forKey: "logPath")
        defaults.set(depuracion, forKey: "debugLog")
        defaults.set(revisarPegado, forKey: "ndRevisarPegado")
        defaults.set(umbralPegado, forKey: "ndUmbralPegado")
        defaults.set(posicionBotones, forKey: "ndPosicionBotones")
        defaults.set(botonesPorGrupos, forKey: "ndBotonesPorGrupos")
        defaults.set(listaSesiones, forKey: "ndListaSesiones")
        defaults.set(sesionInicio, forKey: "ndSesionInicio")
        defaults.set(terminalLocalInicio, forKey: "ndTerminalLocalInicio")
        defaults.set(buscarActualizaciones, forKey: "ndBuscarActualizaciones")
        defaults.set(enviarIdioma, forKey: "ndEnviarIdioma")
        defaults.set(barra.encoded, forKey: ToolbarLayout.storageKey)
        defaults.synchronize()   // (en Windows no se vuelca solo: sin esto se pierde si la app se cierra a la fuerza)
    }
}

/// Ajustes como los del Mac (`SettingsOverlay`): a la izquierda las secciones (200 de ancho, la elegida con el color
/// de la pestaña y «Cerrar» abajo); a la derecha su formulario con tarjetas del tema (`ThemedFormStyle`: título en
/// acento2, filas separadas por una raya y el pie en pequeño). Todo se aplica al momento (`onChange`).
final class PanelAjustes {
    let view = ScrollViewer()
    var onChange: ((AjustesTerminal) -> Void)?
    var onClose: (() -> Void)?
    var onReloadHighlight: (() -> Void)?
    var onCustomizeHighlight: (() -> Void)?
    var rutaResaltado: (() -> String)?
    var reglasDeVistaPrevia: (() -> HighlightConfig)?
    /// «Buscar ahora»: la ventana hace la consulta y avisa con `setUpdateStatus`.
    var onCheckUpdates: (() -> Void)?
    var onManagePasswords: (() -> Void)?
    var onEditButtons: (() -> Void)?
    var onReloadSessions: (() -> Void)?
    var onRevealSessions: (() -> Void)?
    // Sesiones
    var grupos: (() -> [(String, [SessionProfile])])?
    var rutaSesiones: (() -> String)?
    var onNewSession: (() -> Void)?
    var onImportSessions: (() -> Void)?
    var onEditSession: ((SessionProfile) -> Void)?
    var onDuplicateSession: ((SessionProfile) -> Void)?
    var onDeleteSession: ((SessionProfile) -> Void)?
    var editorListas: (() -> FrameworkElement?)?
    private weak var formularioAnterior: StackPanel?
    var credencialesConNombre: (() -> [String])?
    var onEditarCredencial: ((String?) -> Void)?
    /// «Importar tema…»: los archivos elegidos (varios a la vez, como en el Mac).
    var onElegirTemas: (() throws -> [URL])?
    /// «Exportar .tema…»: dónde guardarlo, con el nombre propuesto (nil = cancelado).
    var onElegirDestino: ((String) -> URL?)?
    var onTemaElegirColor: ((RGB, @escaping (RGB?) -> Void) -> Void)?
    /// Una confirmación como `ThemedAlert.confirm` del Mac: título, explicación, botón (en rojo) y lo que hace.
    var onConfirmar: ((String, String, String, @escaping () -> Void) -> Void)?
    /// Pide un texto de una línea: título, explicación, valor inicial, botón y lo que hace con él.
    var onPedirTexto: ((String, String, String, String, @escaping (String) -> Void) -> Void)?
    /// Las reglas del resaltado (todas, también las apagadas), las de serie y lo que guarda Ajustes de ellas.
    var libroResaltado: (() -> HighlightRuleBook?)?
    /// Escribe un cambio de las reglas; nil = bien, si no, el error.
    var onGuardarReglas: ((HighlightRuleEdit) -> String?)?
    var onRestaurarReglas: (() -> String?)?
    /// El editor de una regla: su puesto en la lista y la regla (nil, nil = una nueva).
    var onEditarRegla: ((Int?, HighlightRule?) -> Void)?
    private var personalizarTema = false
    private var mensajeTema = ""
    /// Lo último que ha pasado con las reglas del resaltado («✓ …» o «✗ …»).
    var mensajeResaltado = ""
    var onElegirCarpetaRegistro: (() -> URL?)?
    var onAbrirRegistro: ((URL) -> Void)?
    var registrosActivos: (() -> [(String, URL, () -> Void)])?

    private static var secciones: [(id: String, titulo: String, glifo: String)] { [
        ("contrasenas", L("Contrase\u{00F1}as"), Glifo.llave), ("sesiones", L("Sesiones"), "\u{E977}"),
        ("listas", L("Listas"), Glifo.lista),
        ("temas", L("Temas"), "\u{E790}"), ("fuentes", L("Fuentes"), "\u{E8D2}"),
        ("resaltado", L("Resaltado"), "\u{E7E6}"), ("botones", L("Botones"), "\u{E8A9}"),
        ("registro", L("Registro"), Glifo.grabar),
        ("terminal", L("Terminal"), Glifo.terminal), ("general", L("General"), Glifo.ajustes),
    ] }

    private(set) var settings = AjustesTerminal()
    private(set) var estilo = EstiloMac(tema: nil)
    private var seccion = "contrasenas"
    private let raiz = Grid()
    private let nav = Grid()
    private let menu = StackPanel()
    private let contenido = ScrollViewer()
    private let cerrar = Button()
    /// (se crea con cada página: un elemento de WinUI no puede estar en dos a la vez, y la anterior aún lo tendría)
    private weak var updateText: TextBlock?
    private var estadoActualizacion = ""
    private var cargando = false
    private var vista: Border?

    init() {
        let colMenu = ColumnDefinition()
        colMenu.width = GridLength(value: 200, gridUnitType: .pixel)
        let colContenido = ColumnDefinition()
        colContenido.width = GridLength(value: 1, gridUnitType: .star)
        raiz.columnDefinitions.append(colMenu)
        raiz.columnDefinitions.append(colContenido)

        for alto in [GridUnitType.star, .auto] {
            let fila = RowDefinition()
            fila.height = GridLength(value: 1, gridUnitType: alto)
            nav.rowDefinitions.append(fila)
        }
        menu.orientation = .vertical
        menu.spacing = 3
        menu.margin = Thickness(left: 8, top: 0, right: 8, bottom: 0)
        cerrar.margin = Thickness(left: 18, top: 10, right: 18, bottom: 18)
        cerrar.horizontalAlignment = .stretch
        cerrar.click.addHandler { [weak self] _, _ in self?.onClose?() }
        AutomationProperties.setAutomationId(cerrar, "Ajustes_Cerrar")
        Grid.setRow(menu, Int32(0))
        Grid.setRow(cerrar, Int32(1))
        nav.children.append(menu)
        nav.children.append(cerrar)
        Grid.setColumn(nav, Int32(0))
        contenido.verticalScrollBarVisibility = .auto
        contenido.horizontalScrollBarVisibility = .disabled
        Grid.setColumn(contenido, Int32(1))
        raiz.children.append(nav)
        raiz.children.append(contenido)

        view.content = raiz
        view.verticalScrollBarVisibility = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
    }

    /// Alto de la tarjeta: hasta 720, como el Mac, o lo que deje la ventana.
    func ajustarAlto(_ disponible: Double) { raiz.height = max(320, min(720, disponible)) }

    func show(_ settings: AjustesTerminal, estilo: EstiloMac, seccion: String? = nil) {
        self.settings = settings
        self.estilo = estilo
        if let seccion { self.seccion = seccion }
        construirMenu()
        construirSeccion()
    }

    /// Tras aplicar un cambio que cambia los colores (el tema): se redibuja la sección abierta donde estaba.
    func refrescar(_ settings: AjustesTerminal, estilo: EstiloMac) {
        guard view.visibility == .visible else { return }
        let desplazamiento = contenido.verticalOffset
        show(settings, estilo: estilo)
        _ = try? contenido.changeView(nil, desplazamiento, nil, true)
    }

    func setUpdateStatus(_ text: String) {
        estadoActualizacion = text
        updateText?.text = text
    }

    func cambiar(_ cambio: (inout AjustesTerminal) -> Void) {
        guard !cargando else { return }
        cambio(&settings)
        settings = settings.conTamanoDelTema()
        onChange?(settings)
    }

    // MARK: - navegación

    private func construirMenu() {
        let e = estilo
        nav.background = e.barra
        menu.children.clear()
        let titulo = EstiloMac.letra(L("Ajustes"), tamano: 18, peso: 800, color: e.texto)
        titulo.margin = Thickness(left: 10, top: 18, right: 0, bottom: 14)
        menu.children.append(titulo)
        for (id, texto, glifo) in Self.secciones {
            let elegida = id == seccion
            let fila = StackPanel()
            fila.orientation = .horizontal
            fila.spacing = 10
            let icono = EstiloMac.icono(glifo, tamano: 13, color: elegida ? e.sobrePestana : e.acento2)
            icono.width = 18
            fila.children.append(icono)
            fila.children.append(EstiloMac.letra(texto, tamano: 12.5, peso: elegida ? 700 : 400,
                                                 color: elegida ? e.sobrePestana : e.texto))
            let b = Button()
            e.plano(b)
            b.content = fila
            b.padding = Thickness(left: 10, top: 7, right: 10, bottom: 7)
            b.cornerRadius = EstiloMac.radio(8)
            if elegida { b.background = e.pestana }
            AutomationProperties.setAutomationId(b, "Ajustes_Seccion_\(id)")
            AutomationProperties.setName(b, texto)
            b.click.addHandler { [weak self] _, _ in
                guard let self, self.seccion != id else { return }
                self.seccion = id
                self.construirMenu()
                self.construirSeccion()
                _ = try? self.contenido.changeView(nil, 0, nil, true)
            }
            menu.children.append(b)
        }
        let cierre = StackPanel()
        cierre.orientation = .horizontal
        cierre.spacing = 6
        cierre.horizontalAlignment = .center
        cierre.children.append(EstiloMac.icono(Glifo.cerrar, tamano: 10, color: e.texto))
        cierre.children.append(EstiloMac.letra(L("Cerrar"), tamano: 12, peso: 500, color: e.texto))
        cerrar.content = cierre
        vestir(cerrar)
    }

    func construirSeccion() {
        cargando = true
        defer { cargando = false }
        formularioAnterior?.children.clear()
        let formulario = StackPanel()
        formularioAnterior = formulario
        formulario.orientation = .vertical
        formulario.spacing = 18
        formulario.padding = Thickness(left: 18, top: 18, right: 18, bottom: 18)
        vista = nil
        switch seccion {
        case "sesiones": seccionSesiones(formulario)
        case "listas":
            if let gestor = editorListas?() { formulario.children.append(gestor) }
        case "temas": seccionTemas(formulario)
        case "fuentes": seccionFuentes(formulario)
        case "resaltado": seccionResaltado(formulario)
        case "botones": seccionBotones(formulario)
        case "registro": seccionRegistro(formulario)
        case "terminal": seccionTerminal(formulario)
        case "general": seccionGeneral(formulario)
        default: seccionContrasenas(formulario)
        }
        contenido.content = formulario
    }

    // MARK: - formulario con el tema (ThemedFormStyle del Mac)

    /// Un apartado: su título (11 negrita, acento2), la tarjeta con las filas y el pie (10,5, apagado).
    func apartado(_ titulo: String?, _ filas: [FrameworkElement], pie: String? = nil, en formulario: StackPanel) {
        let e = estilo
        let caja = StackPanel()
        caja.orientation = .vertical
        caja.spacing = 6
        if let titulo, !titulo.isEmpty {
            let t = EstiloMac.letra(titulo, tamano: 11, peso: 700, color: e.acento2)
            t.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0)
            caja.children.append(t)
        }
        let lista = StackPanel()
        lista.orientation = .vertical
        for (i, fila) in filas.enumerated() {
            if i > 0 {
                let raya = Border()
                raya.height = 1
                raya.background = e.panel
                lista.children.append(raya)
            }
            fila.margin = Thickness(left: 12, top: 7, right: 12, bottom: 7)
            lista.children.append(fila)
        }
        let tarjeta = Border()
        tarjeta.child = lista
        tarjeta.background = e.panel(alfa: 0.45)
        tarjeta.borderBrush = e.acento(alfa: 0.35)
        tarjeta.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        tarjeta.cornerRadius = EstiloMac.radio(6)
        caja.children.append(tarjeta)
        if let pie, !pie.isEmpty {
            let p = TextBlock()
            p.text = pie
            p.fontSize = 10.5
            p.foreground = e.apagado
            p.textWrapping = .wrap
            p.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0)
            caja.children.append(p)
        }
        formulario.children.append(caja)
    }

    /// Etiqueta a la izquierda y el control a la derecha (`ThemedLabeledStyle`).
    func fila(_ etiqueta: String, _ control: FrameworkElement, id: String? = nil) -> Grid {
        let g = Grid()
        let c0 = ColumnDefinition()
        c0.width = GridLength(value: 1, gridUnitType: .star)
        let c1 = ColumnDefinition()
        c1.width = GridLength(value: 1, gridUnitType: .auto)
        g.columnDefinitions.append(c0)
        g.columnDefinitions.append(c1)
        let t = texto(etiqueta)
        t.verticalAlignment = .center
        t.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
        control.verticalAlignment = .center
        Grid.setColumn(t, Int32(0))
        Grid.setColumn(control, Int32(1))
        g.children.append(t)
        g.children.append(control)
        AutomationProperties.setName(control, etiqueta)
        if let id { AutomationProperties.setAutomationId(control, id) }
        return g
    }

    func texto(_ s: String, tamano: Double = 12, apagado: Bool = false) -> TextBlock {
        let t = TextBlock()
        t.text = s
        t.fontSize = tamano
        t.fontFamily = EstiloMac.fuenteInterfaz
        t.textWrapping = .wrap
        t.foreground = apagado ? estilo.apagado : estilo.texto
        return t
    }

    func nota(_ s: String) -> TextBlock { texto(s, tamano: 11, apagado: true) }

    /// Interruptor del tema (`ThemedSwitchStyle`): la etiqueta y el interruptor a la derecha.
    private func interruptor(_ etiqueta: String, _ valor: Bool, id: String,
                             _ alCambiar: @escaping (inout AjustesTerminal, Bool) -> Void) -> Grid {
        let s = ToggleSwitch()
        s.isOn = valor
        s.onContent = ""
        s.offContent = ""
        s.minWidth = 0
        s.toggled.addHandler { [weak self] origen, _ in
            guard let s = origen as? ToggleSwitch else { return }
            let on = s.isOn
            self?.cambiar { alCambiar(&$0, on) }
        }
        return fila(etiqueta, s, id: id)
    }

    func selector(_ opciones: [(valor: String, texto: String)], _ actual: String, ancho: Double = 240,
                          _ alCambiar: @escaping (inout AjustesTerminal, String) -> Void) -> ComboBox {
        let c = ComboBox()
        c.minWidth = ancho
        for o in opciones { c.items.append(o.texto) }
        c.selectedIndex = Int32(opciones.firstIndex { $0.valor == actual } ?? 0)
        c.selectionChanged.addHandler { [weak self] origen, _ in
            guard let c = origen as? ComboBox, opciones.indices.contains(Int(c.selectedIndex)) else { return }
            let valor = opciones[Int(c.selectedIndex)].valor
            self?.cambiar { alCambiar(&$0, valor) }
        }
        return c
    }

    /// Botones de una sola elección, juntos (`ThemedSegmented`).
    private func segmentos(_ opciones: [(valor: String, texto: String)], _ actual: String, id: String,
                           _ elegir: @escaping (String) -> Void) -> StackPanel {
        let e = estilo
        let s = StackPanel()
        s.orientation = .horizontal
        s.spacing = 2
        for o in opciones {
            let b = Button()
            let on = o.valor == actual
            b.content = EstiloMac.letra(o.texto, tamano: 12, peso: on ? 600 : 400, color: on ? e.sobrePestana : e.texto)
            b.background = on ? e.pestana : e.panel(alfa: 0.6)
            b.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            b.cornerRadius = EstiloMac.radio(5)
            b.padding = Thickness(left: 12, top: 4, right: 12, bottom: 4)
            AutomationProperties.setAutomationId(b, "\(id)_\(o.valor)")
            b.click.addHandler { [weak self] _, _ in
                guard let self, !self.cargando else { return }
                elegir(o.valor)
                self.construirSeccion()
            }
            s.children.append(b)
        }
        return s
    }

    func vestir(_ b: Button) {
        let e = estilo
        b.background = e.panel(alfa: 0.6)
        b.borderBrush = e.acento(alfa: 0.6)
        b.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        b.cornerRadius = EstiloMac.radio(5)
        b.minHeight = 24
        b.padding = Thickness(left: 10, top: 2, right: 10, bottom: 2)
    }

    func boton(_ titulo: String, id: String, _ accion: @escaping () -> Void) -> Button {
        let b = Button()
        b.content = EstiloMac.letra(titulo, tamano: 12, peso: 500, color: estilo.texto)
        vestir(b)
        AutomationProperties.setAutomationId(b, id)
        AutomationProperties.setName(b, titulo)
        b.click.addHandler { _, _ in accion() }
        return b
    }

    func enLinea(_ elementos: [FrameworkElement], separacion: Double = 8) -> StackPanel {
        let s = StackPanel()
        s.orientation = .horizontal
        s.spacing = separacion
        for x in elementos {
            x.verticalAlignment = .center
            s.children.append(x)
        }
        return s
    }

    /// Etiqueta, deslizador que ocupa lo que quede y el valor a la derecha (50 de ancho).
    private func deslizador(_ etiqueta: String, rango: ClosedRange<Double>, paso: Double, valor: Double, id: String,
                            formato: @escaping (Double) -> String,
                            _ alCambiar: @escaping (inout AjustesTerminal, Double) -> Void) -> Grid {
        let g = Grid()
        for tipo in [GridUnitType.auto, .star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            g.columnDefinitions.append(c)
        }
        let t = texto(etiqueta)
        t.verticalAlignment = .center
        t.margin = Thickness(left: 0, top: 0, right: 12, bottom: 0)
        let s = Slider()
        s.minimum = rango.lowerBound
        s.maximum = rango.upperBound
        s.stepFrequency = paso
        s.value = valor
        s.verticalAlignment = .center
        AutomationProperties.setAutomationId(s, id)
        AutomationProperties.setName(s, etiqueta)
        let v = texto(formato(valor))
        v.width = 50
        v.textAlignment = .right
        v.verticalAlignment = .center
        s.valueChanged.addHandler { [weak self] _, args in
            guard let x = args?.newValue else { return }
            v.text = formato(x)
            self?.cambiar { alCambiar(&$0, x) }
        }
        Grid.setColumn(t, Int32(0))
        Grid.setColumn(s, Int32(1))
        Grid.setColumn(v, Int32(2))
        g.children.append(t)
        g.children.append(s)
        g.children.append(v)
        return g
    }

    // MARK: - Contraseñas

    private func seccionContrasenas(_ f: StackPanel) {
        apartado(L("Contrase\u{00F1}as"), [
            fila(L("Las del Administrador de credenciales"),
                 boton(L("Gestionar contrase\u{00F1}as\u{2026}"), id: "Ajustes_GestionarContrasenas") { [weak self] in
                     self?.onManagePasswords?()
                 }),
        ], pie: L("Guarda aquí una contraseña con un nombre (por ejemplo, «Red») y elígela en los equipos que la usen. Si cambia, la cambias sólo aquí."),
           en: f)
        let modos: [(PasswordAutomation.Mode, String)] = [(.autoType, L("Ponerla sola")), (.suggest, L("Preguntarme antes (sale un botón)")),
                                                         (.off, L("No hacer nada"))]
        apartado(L("Al conectar"), [
            interruptor(L("Poner mi contraseña guardada al conectar"), settings.contrasenaAutomatica,
                        id: "Contrasenas_Automatica") { $0.contrasenaAutomatica = $1 },
            interruptor(L("Ofrecer guardar la que escribo yo"), settings.ofrecerGuardar,
                        id: "Contrasenas_OfrecerGuardar") { $0.ofrecerGuardar = $1 },
            fila(L("Cuando un equipo pide contraseña"), selector(modos.map { ($0.0.rawValue, $0.1) }, settings.modoClaveEquipo.rawValue) {
                $0.modoClaveEquipo = PasswordAutomation.Mode(rawValue: $1) ?? .suggest
            }),
        ], pie: L("Sólo la del mismo usuario que piden. Los códigos de un solo uso, siempre a mano."), en: f)
        let disponibles = credencialesConNombre?() ?? []
        var opciones = [("", L("Ninguna (preguntarme)"))] + disponibles.map { ($0, "🔑 \($0)") }
        let actual = settings.clavePorDefecto
        if !actual.isEmpty, !disponibles.contains(actual) {
            opciones.append((actual, L("\(actual) (no está en el Llavero)")))
        }
        var filas: [FrameworkElement] = [
            fila(L("Contraseña para los equipos que no tengan una propia"), selector(opciones, actual) { [weak self] ajustes, valor in
                ajustes.clavePorDefecto = valor
                self?.reconstruirContrasenas()
            }),
            boton(L("Nueva…"), id: "Contrasenas_Nueva") { [weak self] in self?.onEditarCredencial?(nil) },
        ]
        if !actual.isEmpty {
            let usuario = TextBox()
            usuario.text = settings.usuarioClavePorDefecto
            usuario.placeholderText = L("tu.usuario")
            usuario.minWidth = 240
            let falta = texto(L("Indica el usuario para activar la credencial predeterminada."), tamano: 11)
            falta.foreground = estilo.aviso
            let sinUsuario = { (u: String) in u.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            falta.visibility = sinUsuario(usuario.text) ? .visible : .collapsed
            usuario.textChanged.addHandler { [weak self] origen, _ in
                guard let campo = origen as? TextBox else { return }
                falta.visibility = sinUsuario(campo.text) ? .visible : .collapsed
                self?.cambiar { $0.usuarioClavePorDefecto = campo.text }
            }
            filas.append(fila(L("Usuario, tal cual lo pide el equipo"), usuario))
            filas.append(falta)
            let editar = boton(L("Editar credencial…"), id: "Contrasenas_Editar") { [weak self] in self?.onEditarCredencial?(actual) }
            editar.isEnabled = disponibles.contains(actual)
            filas.append(editar)
        }
        apartado(L("Por defecto"), filas,
                 pie: L("Sólo se usa cuando el equipo pide ese mismo usuario. Si has elegido otra en una sesión, manda la de la sesión."), en: f)
    }

    private func reconstruirContrasenas() {
        _ = try? raiz.dispatcherQueue?.tryEnqueue { [weak self] in
            guard let self, seccion == "contrasenas" else { return }
            construirSeccion()
        }
    }

    // MARK: - Sesiones (el gestor de la lista)

    private func seccionSesiones(_ f: StackPanel) {
        let grupos = self.grupos?() ?? []
        let total = grupos.reduce(0) { $0 + $1.1.count }
        apartado(L("Sesiones"), [
            enLinea([
                boton(L("Nueva sesi\u{00F3}n"), id: "Ajustes_NuevaSesion") { [weak self] in self?.onNewSession?() },
                boton(L("Importar\u{2026}"), id: "Ajustes_ImportarSesiones") { [weak self] in self?.onImportSessions?() },
                boton(L("Recargar"), id: "Ajustes_RecargarLista") { [weak self] in self?.onReloadSessions?() },
            ]),
        ], pie: L("\(total) sesiones \u{00B7} anotaciones: # @grupo, # @clave, # @clave-grupo, # @desc, # @telnet"), en: f)
        for (grupo, perfiles) in grupos {
            let filas: [FrameworkElement] = perfiles.map { perfil in
                let g = Grid()
                for tipo in [GridUnitType.auto, .star, .auto] {
                    let c = ColumnDefinition()
                    c.width = GridLength(value: 1, gridUnitType: tipo)
                    g.columnDefinitions.append(c)
                }
                let nombre = EstiloMac.letra(perfil.name, tamano: 12, peso: 600, color: estilo.texto)
                nombre.margin = Thickness(left: 0, top: 0, right: 8, bottom: 0)
                let detalle = EstiloMac.letra("\(perfil.transport.label) \u{00B7} \(perfil.endpoint.description)",
                                              tamano: 11, color: estilo.apagado)
                let acciones = enLinea([
                    boton(L("Editar\u{2026}"), id: "Ajustes_Editar_\(perfil.name)") { [weak self] in self?.onEditSession?(perfil) },
                    boton(L("Duplicar"), id: "Ajustes_Duplicar_\(perfil.name)") { [weak self] in self?.onDuplicateSession?(perfil) },
                    boton(L("Borrar\u{2026}"), id: "Ajustes_Borrar_\(perfil.name)") { [weak self] in self?.onDeleteSession?(perfil) },
                ], separacion: 6)
                Grid.setColumn(nombre, Int32(0))
                Grid.setColumn(detalle, Int32(1))
                Grid.setColumn(acciones, Int32(2))
                detalle.verticalAlignment = .center
                nombre.verticalAlignment = .center
                g.children.append(nombre)
                g.children.append(detalle)
                g.children.append(acciones)
                return g
            }
            apartado(grupo, filas, en: f)
        }
        if let ruta = rutaSesiones?() {
            apartado(nil, [nota(L("Archivo: \(ruta)"))], en: f)
        }
    }

    // MARK: - Temas

    private func seccionTemas(_ f: StackPanel) {
        let temas = TemasTerminal.disponibles()
        let actual = settings.temaPersonalizado() ?? estilo.tema
        let vista = Border()
        vista.height = 190
        self.vista = vista
        pintarVista(actual)
        f.children.append(vista)
        var controles: [FrameworkElement] = [
            interruptor(L("Seguir a Windows (claro / oscuro)"), settings.temaAuto, id: "Temas_SeguirSistema") {
                $0.temaAuto = $1
            },
        ]
        if settings.temaAuto {
            let opciones = temas.map { ($0.id, $0.name) }
            controles.append(fila(L("Claro"), selector(opciones, settings.temaClaro) { $0.temaClaro = $1 }))
            controles.append(fila(L("Oscuro"), selector(opciones, settings.temaOscuro) { $0.temaOscuro = $1 }))
        }
        controles.append(enLinea([
            boton(L("Personalizar colores…"), id: "Temas_Personalizar") { [weak self] in
                guard let self else { return }
                personalizarTema.toggle()
                construirSeccion()
            },
            boton(L("Importar tema…"), id: "Temas_Importar") { [weak self] in self?.importarTema() },
        ]))
        if !mensajeTema.isEmpty { controles.append(nota(mensajeTema)) }
        apartado(nil, controles, en: f)
        if personalizarTema { colores(actual, en: f) }
        f.children.append(nota(L("Pasa el rat\u{00F3}n por un tema para verlo arriba; p\u{00FA}lsalo y se aplica al momento a toda la app.")))

        // (como `ThemeGallery`: por grupos del núcleo, cada tarjeta con sus colores a medida y su etiqueta)
        for (grupo, lista) in ThemeLibrary.grouped(TemasTerminal.biblioteca().all(), group: { $0.theme.group }) {
            let cabecera = Grid()
            for tipo in [GridUnitType.auto, .star, .auto] {
                let c = ColumnDefinition()
                c.width = GridLength(value: 1, gridUnitType: tipo)
                cabecera.columnDefinitions.append(c)
            }
            let nombre = EstiloMac.letra(ThemeLibrary.groupTitle(grupo), tamano: 11, peso: 700, color: estilo.acento2)
            nombre.characterSpacing = 100
            let raya = Border()
            raya.height = 1
            raya.background = estilo.panel
            raya.margin = Thickness(left: 10, top: 0, right: 10, bottom: 0)
            raya.verticalAlignment = .center
            let cuenta = EstiloMac.letra("\(lista.count)", tamano: 11, color: estilo.apagado)
            Grid.setColumn(nombre, Int32(0))
            Grid.setColumn(raya, Int32(1))
            Grid.setColumn(cuenta, Int32(2))
            cabecera.children.append(nombre)
            cabecera.children.append(raya)
            cabecera.children.append(cuenta)
            cabecera.margin = Thickness(left: 0, top: 6, right: 0, bottom: -6)
            f.children.append(cabecera)
            var filaActual: StackPanel?
            for (i, item) in lista.enumerated() {
                if i % 3 == 0 {
                    let nueva = StackPanel()
                    nueva.orientation = .horizontal
                    nueva.spacing = 12
                    nueva.margin = Thickness(left: 0, top: 0, right: 0, bottom: -6)
                    f.children.append(nueva)
                    filaActual = nueva
                }
                filaActual?.children.append(tarjetaTema(item.theme, origen: item.source))
            }
        }
    }

    /// Como el Mac: varios .tema a la vez, sin cambiar de tema; lo que pasa con cada uno, en la nota.
    private func importarTema() {
        do {
            let archivos = try onElegirTemas?() ?? []
            guard !archivos.isEmpty else { return }
            let biblioteca = TemasTerminal.biblioteca()
            mensajeTema = archivos.map(biblioteca.importReport).joined(separator: " · ")
        } catch {
            mensajeTema = "✗ " + error.localizedDescription
        }
        construirSeccion()
    }

    /// Quita un tema importado y sus colores a medida; si era el elegido, se vuelve al original (como el Mac).
    private func quitarTema(_ id: String) {
        do {
            try TemasTerminal.biblioteca().remove(id)
        } catch {
            ErrorLog.warning("temas", "quitar \(id): \(error.localizedDescription)")
            mensajeTema = "✗ " + error.localizedDescription
            construirSeccion()
            return
        }
        cambiar {
            $0.coloresTema[id] = nil
            if $0.temaTerminal == id { $0.temaTerminal = Theme.builtIn.id }
        }
        construirSeccion()
    }

    /// «Personalizar colores» (`ThemeColorsEditor` del Mac): cada color con su nombre real, en negrita si es a medida,
    /// su aviso de contraste y «Volver al color del tema»; los 16 ANSI; restablecer, guardar como tema y exportar.
    // no verificado en Windows
    private func colores(_ tema: Theme, en f: StackPanel) {
        let capa = ThemeOverrides(settings.coloresTema[tema.id] ?? [:])
        let avisos = ThemeOverrides.warningsByKey(tema)
        var filas: [FrameworkElement] = []
        var linea: [FrameworkElement] = []
        for clave in ThemeOverrides.colorKeys {
            let titulo = ThemeOverrides.labels[clave] ?? clave
            let color = ThemeOverrides.color(clave, in: tema)
            let nombres = StackPanel()
            nombres.orientation = .vertical
            nombres.children.append(EstiloMac.letra(titulo, tamano: 12, peso: capa[clave] != nil ? 700 : 400, color: estilo.texto))
            let uso = EstiloMac.letra(ThemeOverrides.uses[clave] ?? "", tamano: 10.5, color: estilo.apagado)
            uso.textWrapping = .wrap
            uso.maxWidth = 130
            nombres.children.append(uso)
            nombres.children.append(EstiloMac.letra(color.nombre, tamano: 10.5, color: estilo.apagado))
            var partes: [FrameworkElement] = [elegirColor(clave, L("Elegir el color de «\(titulo)»"), color, tema: tema.id), nombres]
            if let aviso = avisos[clave] { partes.append(iconoAviso(aviso)) }
            if capa[clave] != nil { partes.append(volverAlColor(clave, tema: tema.id)) }
            let celda = enLinea(partes, separacion: 6)
            celda.width = 210
            linea.append(celda)
            if linea.count == 3 { filas.append(enLinea(linea, separacion: 6)); linea = [] }
        }
        if !linea.isEmpty { filas.append(enLinea(linea, separacion: 6)) }
        filas.append(nota(ThemeOverrides.usesNote))
        filas.append(EstiloMac.letra(L("Colores ANSI del terminal"), tamano: 11.5, peso: 700, color: estilo.acento2))
        filas.append(nota(ThemeOverrides.ansiNote))
        for inicio in [0, 8] {
            filas.append(enLinea((inicio..<inicio + 8).map { i in
                let clave = "ansi\(i)"
                let color = tema.ansi[i]
                let celda = StackPanel()
                celda.orientation = .vertical
                celda.spacing = 2
                celda.width = 56
                celda.children.append(elegirColor(clave, L("ANSI \(String(i)) (\(ThemeOverrides.ansiName(i))): \(color.nombre)"), color, tema: tema.id))
                celda.children.append(EstiloMac.letra(ThemeOverrides.ansiName(i % 8), tamano: 10.5, color: estilo.apagado))
                var pie: [FrameworkElement] = [EstiloMac.letra("\(i)", tamano: 10.5, peso: capa[clave] != nil ? 700 : 400,
                                                               color: estilo.apagado)]
                if let aviso = avisos[clave] { pie.append(iconoAviso(aviso)) }
                if capa[clave] != nil { pie.append(volverAlColor(clave, tema: tema.id)) }
                celda.children.append(enLinea(pie, separacion: 2))
                return celda
            }, separacion: 6))
        }
        if !avisos.isEmpty {
            let aviso = EstiloMac.letra(L("Algunos colores se leen mal sobre el fondo (⚠). Puedes dejarlos así."), tamano: 11,
                                        color: estilo.aviso)
            aviso.textWrapping = .wrap
            filas.append(aviso)
        }
        let restaurar = boton(L("Restablecer todo"), id: "Temas_Restablecer") { [weak self] in
            self?.onConfirmar?(L("¿Volver a los colores del tema «\(tema.name)»?"), L("Se quitan todos sus colores a medida."),
                               L("Restablecer todo")) { [weak self] in self?.cambiar { $0.coloresTema[tema.id] = nil } }
        }
        restaurar.isEnabled = !capa.isEmpty
        filas.append(enLinea([
            restaurar,
            boton(L("Guardar como tema nuevo…"), id: "Temas_GuardarNuevo") { [weak self] in self?.guardarTemaNuevo(tema) },
            boton(L("Exportar .tema…"), id: "Temas_Exportar") { [weak self] in self?.exportarTema(tema) },
        ]))
        let titulo = L("Personalizar colores (tema «\(tema.name)»)") + (capa.isEmpty ? "" : " · " + L("personalizado"))
        apartado(titulo, filas, pie: L("Sólo cambian este tema y no tocan su archivo .tema: los demás temas siguen igual."), en: f)
    }

    /// ⚠ con el contraste en la ayuda (como el Mac).
    private func iconoAviso(_ aviso: ThemeOverrides.ContrastWarning) -> TextBlock {
        let texto = L("Se lee mal: contraste \(String(format: "%.1f", aviso.ratio)):1 (mínimo \(String(format: "%.1f", aviso.minimum)):1)")
        let icono = EstiloMac.icono(Glifo.aviso, tamano: 11, color: estilo.aviso)
        ToolTipService.setToolTip(icono, texto)
        AutomationProperties.setName(icono, texto)
        return icono
    }

    /// ↶ «Volver al color del tema» de un color a medida.
    private func volverAlColor(_ clave: String, tema: String) -> Button {
        botonDeshacer { [weak self] in
            self?.cambiar {
                var capa = ThemeOverrides($0.coloresTema[tema] ?? [:])
                capa[clave] = nil
                $0.coloresTema[tema] = capa.stored
            }
        }
    }

    /// (Segoe: «Deshacer»; aquí y no en `Glifo`, que tocan otros cambios)
    static let glifoDeshacer = "\u{E7A7}"

    /// El tema con sus colores a medida, como uno nuevo entre los importados; y se pasa a él (como el Mac).
    private func guardarTemaNuevo(_ tema: Theme) {
        let biblioteca = TemasTerminal.biblioteca()
        let carpeta = AppPaths.tilde(biblioteca.importDirectory.path)
        onPedirTexto?(L("Guardar como tema nuevo"), L("Con los colores de ahora. Se guarda en \(carpeta)."),
                      L("\(tema.name) a medida"), L("Guardar")) { [weak self] nombre in
            guard let self else { return }
            do {
                let nuevo = try biblioteca.saveNew(tema, name: nombre)
                mensajeTema = L("✓ Tema «\(nuevo.name)» guardado en \(carpeta)")
                cambiar { $0.temaAuto = false; $0.temaTerminal = nuevo.id }
            } catch {
                ErrorLog.warning("temas", "guardar como tema nuevo: \(error.localizedDescription)")
                mensajeTema = "✗ " + error.localizedDescription
            }
        }
    }

    /// El tema con sus colores a medida, a un .tema donde digas (con otro id: al importarlo no sustituye al de la app).
    private func exportarTema(_ tema: Theme) {
        guard let destino = onElegirDestino?("\(tema.id)-a-medida.tema") else { return }
        do {
            try SafeFile.write(tema.temaText, to: destino)
            mensajeTema = L("✓ Tema exportado a \(AppPaths.tilde(destino.path))")
        } catch {
            ErrorLog.error("temas", "exportar \(destino.lastPathComponent): \(error.localizedDescription)")
            mensajeTema = "✗ " + error.localizedDescription
        }
        construirSeccion()
    }

    /// La muestra del color, que abre el selector (`ayuda`: lo que dice al pasar el ratón y al lector de pantalla).
    private func elegirColor(_ clave: String, _ ayuda: String, _ actual: RGB, tema: String) -> Button {
        let muestra = Button()
        vestir(muestra)
        muestra.background = EstiloMac.pincel(actual.opaque)
        muestra.width = clave.hasPrefix("ansi") ? 40 : 30
        muestra.height = 22
        AutomationProperties.setName(muestra, ayuda)
        ToolTipService.setToolTip(muestra, ayuda)
        muestra.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            onTemaElegirColor?(actual) { nuevo in
                guard let nuevo else { return }
                self.cambiar {
                    var capa = ThemeOverrides($0.coloresTema[tema] ?? [:])
                    capa[clave] = nuevo
                    $0.coloresTema[tema] = capa.stored
                }
            }
        }
        return muestra
    }

    /// La vista previa de arriba (`ThemePreview`): una app en pequeño con los colores del tema.
    private func pintarVista(_ original: Theme) {
        guard let vista else { return }
        let t = original.solid
        func p(_ c: RGB, _ a: Double = 1) -> SolidColorBrush { EstiloMac.pincel(c, alfa: a) }
        let pila = StackPanel()
        pila.orientation = .vertical
        let barra = Grid()
        barra.background = p(t.bar)
        barra.height = 34
        for tipo in [GridUnitType.auto, .auto, .star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            barra.columnDefinitions.append(c)
        }
        func pestana(_ texto: String, _ activa: Bool) -> Border {
            let b = Border()
            b.background = activa ? p(t.tab) : p(t.panel, 0.6)
            b.cornerRadius = EstiloMac.radio(8)
            b.padding = Thickness(left: 10, top: 3, right: 10, bottom: 3)
            b.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
            b.verticalAlignment = .center
            b.child = EstiloMac.letra("\u{25CF} " + texto, tamano: 11, peso: 600, color: activa ? p(t.onTab) : p(t.accent2))
            return b
        }
        let p1 = pestana("core-01", true)
        let p2 = pestana("bastion", false)
        let nombre = EstiloMac.letra(original.name.uppercased(), tamano: 10, peso: 600, color: p(t.dim))
        nombre.characterSpacing = 150
        nombre.margin = Thickness(left: 0, top: 0, right: 12, bottom: 0)
        let hora = EstiloMac.letra("23:18", tamano: 10, peso: 600, color: p(t.accent))
        hora.margin = Thickness(left: 0, top: 0, right: 12, bottom: 0)
        let derecha = enLinea([nombre, hora], separacion: 0)
        Grid.setColumn(p1, Int32(0))
        Grid.setColumn(p2, Int32(1))
        Grid.setColumn(derecha, Int32(3))
        barra.children.append(p1)
        barra.children.append(p2)
        barra.children.append(derecha)
        let linea = Border()
        linea.height = 2
        linea.background = p(t.tab)
        let salida = TextBlock()
        salida.fontFamily = FontFamily("Consolas")
        salida.fontSize = 12
        salida.lineHeight = 18
        salida.margin = Thickness(left: 12, top: 8, right: 12, bottom: 8)
        let trozos: [(String, RGB)] = [
            ("core-01", t.accent), ("#show ip interface brief\n", t.text),
            ("GigabitEthernet0/0/0   ", t.accent2), ("192.0.2.11    ", t.special), ("up          ", t.good), ("up\n", t.good),
            ("TenGigabitEthernet0/1  ", t.accent2), ("203.0.113.5   ", t.special), ("down        ", t.bad), ("down\n", t.bad),
            ("%LINK-3-UPDOWN", t.bad), (": Interface Gi0/0/1, changed state to ", t.text), ("up", t.good),
        ]
        for (texto, color) in trozos {
            let r = Run()
            r.text = texto
            r.foreground = p(color)
            salida.inlines.append(r)
        }
        pila.children.append(barra)
        pila.children.append(linea)
        pila.children.append(salida)
        vista.child = pila
        vista.background = p(t.background)
        vista.cornerRadius = EstiloMac.radio(10)
        vista.borderBrush = p(t.accent, 0.4)
        vista.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
    }

    /// Una tarjeta de la galería (`ThemeGallery`): muestra con sus colores (a medida, si los tiene) arriba y el pie del
    /// color de la pestaña con su etiqueta («importado», «local», «personalizado»); clic derecho: usar o quitar.
    private func tarjetaTema(_ original: Theme, origen: ThemeLibrary.Source) -> Button {
        let capa = settings.coloresTema[original.id].map { ThemeOverrides($0) }
        let t = ThemeOverrides.effective(original, capa, solid: true)
        let activo = original.id == settings.idTemaActual
        func p(_ c: RGB, _ a: Double = 1) -> SolidColorBrush { EstiloMac.pincel(c, alfa: a) }

        let muestra = TextBlock()
        muestra.fontFamily = FontFamily("Consolas")
        muestra.fontSize = 10
        muestra.lineHeight = 15
        for (texto, color) in [("admin@core-01", t.accent), ("> show int\n", t.text), ("xe-0/0/1 ", t.text), ("up ", t.good),
                               ("192.0.2.1 ", t.accent2), ("down", t.bad)] {
            let r = Run()
            r.text = texto
            r.foreground = p(color)
            muestra.inlines.append(r)
        }
        let arriba = Border()
        arriba.background = p(t.background)
        arriba.padding = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        arriba.child = muestra

        let pie = Grid()
        let c0 = ColumnDefinition()
        c0.width = GridLength(value: 1, gridUnitType: .star)
        let c1 = ColumnDefinition()
        c1.width = GridLength(value: 1, gridUnitType: .auto)
        pie.columnDefinitions.append(c0)
        pie.columnDefinitions.append(c1)
        let textos = StackPanel()
        textos.orientation = .vertical
        textos.children.append(EstiloMac.letra(original.name, tamano: 12, peso: 700, color: p(t.onTab)))
        let etiqueta = origen.badge(custom: capa?.isEmpty == false) ?? original.fonts.first ?? original.group
        textos.children.append(EstiloMac.letra(etiqueta, tamano: 10, color: p(t.onTab, 0.75)))
        Grid.setColumn(textos, Int32(0))
        pie.children.append(textos)
        if activo {
            let marca = EstiloMac.icono("\u{E73E}", tamano: 14, color: p(t.onTab))
            Grid.setColumn(marca, Int32(1))
            pie.children.append(marca)
        }
        let abajo = Border()
        abajo.background = p(t.tab)
        abajo.padding = Thickness(left: 10, top: 6, right: 10, bottom: 7)
        abajo.child = pie

        let pila = StackPanel()
        pila.orientation = .vertical
        pila.children.append(arriba)
        pila.children.append(abajo)
        let marco = Border()
        marco.child = pila
        marco.cornerRadius = EstiloMac.radio(10)
        marco.borderBrush = p(t.accent, activo ? 1 : 0.5)
        marco.borderThickness = activo ? Thickness(left: 2, top: 2, right: 2, bottom: 2)
                                       : Thickness(left: 1, top: 1, right: 1, bottom: 1)

        let b = Button()
        b.content = marco
        b.width = 196
        b.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        b.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        b.background = estilo.transparente
        b.cornerRadius = EstiloMac.radio(10)
        b.horizontalContentAlignment = .stretch
        if !original.summary.isEmpty { ToolTipService.setToolTip(b, original.summary) }
        AutomationProperties.setAutomationId(b, "Tema_\(original.id)")
        AutomationProperties.setName(b, original.name)
        b.pointerEntered.addHandler { [weak self] _, _ in self?.pintarVista(t) }
        b.pointerExited.addHandler { [weak self] _, _ in
            guard let self else { return }
            self.pintarVista(self.settings.temaPersonalizado() ?? self.estilo.tema)
        }
        b.click.addHandler { [weak self] _, _ in
            self?.cambiar { $0.temaAuto = false; $0.temaTerminal = original.id }
        }
        // no verificado en Windows
        let menu = MenuFlyout()
        let usar = MenuFlyoutItem()
        usar.text = L("Usar «\(original.name)»")
        usar.click.addHandler { [weak self] _, _ in self?.cambiar { $0.temaAuto = false; $0.temaTerminal = original.id } }
        menu.items.append(usar)
        if origen == .imported {
            let quitar = MenuFlyoutItem()
            quitar.text = L("Quitar (importado)")
            quitar.click.addHandler { [weak self] _, _ in self?.quitarTema(original.id) }
            menu.items.append(quitar)
        }
        b.contextFlyout = menu
        return b
    }

    // MARK: - Fuentes

    /// Las fuentes de este Windows (registro y carpeta Fonts de la app), leídas una vez por sesión.
    private static let fuentesInstaladas = InstalledFonts.windows(appFonts: Arranque.carpetaFuentes)

    private func seccionFuentes(_ f: StackPanel) {
        let tema = settings.temaPersonalizado() ?? estilo.tema
        // (como el Mac: las que no están, marcadas, y si falta la elegida, el aviso de la que se usa en su lugar)
        let instaladas = Self.fuentesInstaladas
        let falta = { (fuente: String) in instaladas.readSystem && !instaladas.contains(fuente) }
        let automatico = min(AjustesTerminal.tamanos.upperBound, max(AjustesTerminal.tamanos.lowerBound, tema.size - 1))
        let muestra = TextBlock()
        muestra.text = "core-01(config)# interface xe-0/0/1\nadmin@core-01> show bgp summary | match Estab"
        muestra.fontFamily = Arranque.familia(settings.fuente)
        muestra.fontSize = Double(settings.tamano)
        muestra.foreground = EstiloMac.pincel(tema.solid.text)
        let caja = Border()
        caja.child = muestra
        caja.background = EstiloMac.pincel(tema.solid.background)
        caja.padding = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        let suplente = "Cascadia Mono"                         // (la que pone VistaTerminal si falta la elegida)
        let aviso = nota("⚠ " + L("«\(settings.fuente)» no está instalada: se usa \(suplente)"))
        aviso.visibility = falta(settings.fuente) ? .visible : .collapsed
        apartado(L("Terminal"), [
            fila(L("Fuente"), selector(AjustesTerminal.fuentes.map { ($0, falta($0) ? L("\($0) (no instalada)") : $0) },
                                       settings.fuente) { $0.fuente = $1 },
                 id: "Ajustes_Fuente"),
            aviso,
            deslizador(L("Tama\u{00F1}o"), rango: Double(AjustesTerminal.tamanos.lowerBound)...Double(AjustesTerminal.tamanos.upperBound),
                       paso: 1, valor: Double(settings.tamano), id: "Ajustes_Tamano",
                       formato: { L("\(Int($0.rounded())) pt") }) {
                $0.tamano = Int($1.rounded())
                $0.tamanoAuto = false
            },
            interruptor(L("Autom\u{00E1}tico: el del tema (\(automatico) pt)"), settings.tamanoAuto, id: "Ajustes_TamanoAuto") {
                $0.tamanoAuto = $1
            },
            deslizador(L("Interlineado"), rango: TerminalFont.lineSpacings, paso: 0.05, valor: settings.interlineado,
                       id: "Ajustes_Interlineado", formato: { String(format: "%.2f", $0) }) {
                $0.interlineado = TerminalFont.lineSpacing($1)
            },
            caja,
        ], en: f)
        let fuentes = ["Segoe UI Variable", "Segoe UI", "Arial", "Tahoma", "Verdana"] + AjustesTerminal.fuentes
        let opciones = [("", L("La del tema (\(tema.uiFonts.first ?? "Segoe UI"))")), ("system", L("Monoespaciada del sistema"))]
            + fuentes.map { ($0, $0) }
        apartado(L("Interfaz"), [
            fila(L("Fuente"), selector(opciones, settings.fuenteInterfaz) { $0.fuenteInterfaz = $1 },
                 id: "Ajustes_FuenteInterfaz"),
        ], en: f)
        // (como el Mac: las que recomiendan los temas, cada una con su letra, para el terminal o la interfaz)
        // no verificado en Windows
        let catalogo: [FrameworkElement] = Theme.fontCatalog(TemasTerminal.disponibles()).map { fuente in
            let nombre = texto(fuente, tamano: 13)
            nombre.fontFamily = Arranque.familia(fuente)
            nombre.width = 220
            var partes: [FrameworkElement] = [nombre]
            if fuente == tema.fonts.first { partes.append(nota(L("oficial de \(tema.name)"))) }
            let terminal = boton(L("Terminal"), id: "Fuentes_Terminal_\(fuente)") { [weak self] in
                self?.cambiar { $0.fuente = fuente }
                self?.construirSeccion()
            }
            terminal.isEnabled = settings.fuente != fuente
            let interfaz = boton(L("Interfaz"), id: "Fuentes_Interfaz_\(fuente)") { [weak self] in
                self?.cambiar { $0.fuenteInterfaz = fuente }
                self?.construirSeccion()
            }
            interfaz.isEnabled = settings.fuenteInterfaz != fuente
            return enLinea(partes + [terminal, interfaz], separacion: 6)
        }
        apartado(L("Fuentes de los temas"), catalogo, pie: L("Si una no está instalada, Windows usa otra parecida."), en: f)
    }

    // MARK: - Resaltado

    /// Como `HighlightSettings` del Mac: encendido, de dónde salen las reglas, la vista previa, los colores con nombre y
    /// la lista de reglas (las tres últimas, en PanelReglasResaltado.swift).
    private func seccionResaltado(_ f: StackPanel) {
        let ruta = rutaResaltado?() ?? "—"
        let cfg = reglasDeVistaPrevia?() ?? HighlightConfig()
        let abrirEnEditor = boton(L("Abrir en el editor…"), id: "Ajustes_ReglasEnEditor") { [weak self] in
            self?.onCustomizeHighlight?()
        }
        ToolTipService.setToolTip(abrirEnEditor, L("Crea una copia personalizada (si no la hay) y la abre en tu editor de texto"))
        var opciones: [FrameworkElement] = [
            interruptor(L("Resaltar la salida de los equipos"), settings.resaltado, id: "Ajustes_Resaltado") {
                $0.resaltado = $1
            },
            fila(L("Reglas"), selector(HighlightSource.allCases.map { ($0.rawValue, $0.label) }, settings.origenResaltado) {
                $0.origenResaltado = $1
            }),
            // (qué hace la opción elegida: antes sólo había cuatro nombres y no se sabía cuál era cuál)
            nota((HighlightSource(rawValue: settings.origenResaltado) ?? .auto).explanation),
            interruptor(L("Con los colores del tema"), settings.coloresResaltadoDelTema,
                        id: "Resaltado_ColoresDelTema") { $0.coloresResaltadoDelTema = $1 },
            fila(ruta, enLinea([
                abrirEnEditor,
                boton(L("Recargar"), id: "Ajustes_RecargarResaltado") { [weak self] in self?.onReloadHighlight?() },
            ], separacion: 6)),
        ]
        if !cfg.problems.isEmpty { opciones.append(nota(L("No se han podido leer: ") + cfg.problems.joined(separator: " · "))) }
        apartado(L("Resaltado tipo ChromaTerm"), opciones,
                 pie: L("Mismo formato que ChromaTerm (description, regex, color «f.cyan bold», exclusive). ")
                    + L("No toca los colores que ya pone el equipo ni las pantallas completas (vi, less, top)."), en: f)

        let tema = settings.temaPersonalizado() ?? estilo.tema
        let muestra = TextBlock()
        muestra.fontFamily = Arranque.familia(settings.fuente)
        muestra.fontSize = Double(settings.tamano)
        muestra.isTextSelectionEnabled = true
        muestra.textWrapping = .wrap
        muestra.foreground = EstiloMac.pincel(tema.text)
        MuestraResaltado.pintar(muestra, HighlightSample.text,
                                con: settings.resaltado ? Highlighter(rules: cfg.rules, palette: cfg.palette) : nil, paleta: cfg.palette)
        let fondo = Border()
        fondo.background = EstiloMac.pincel(tema.solid.background)
        fondo.padding = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        fondo.child = muestra
        apartado(L("Vista previa"), [fondo], en: f)

        apartadoColoresResaltado(f, tema: tema, paleta: cfg.palette)
        apartadoReglas(f)
    }

    // MARK: - Botones

    private func seccionBotones(_ f: StackPanel) {
        apartado(L("Barra"), [
            fila(L("Barra"), segmentos([("arriba", L("Arriba")), ("abajo", L("Abajo")), ("oculta", L("Oculta"))],
                                        settings.posicionBotones, id: "Ajustes_PosicionBotones") { [weak self] valor in
                self?.cambiar { $0.posicionBotones = valor }
            }),
            interruptor(L("Por grupos (\u{2630})"), settings.botonesPorGrupos, id: "Ajustes_BotonesPorGrupos") {
                $0.botonesPorGrupos = $1
            },
        ], pie: L("Con \u{00AB}Por grupos\u{00BB}, un desplegable elige el grupo y s\u{00F3}lo salen sus botones; si no, todos seguidos."), en: f)
        apartado(L("Botones"), [
            fila(L("botones.txt: grupo, modo, nombre, tecla y orden de cada bot\u{00F3}n"),
                 boton(L("Editar los botones\u{2026}"), id: "Ajustes_EditarBotones") { [weak self] in self?.onEditButtons?() }),
        ], en: f)
    }

    // MARK: - Registro

    private func seccionRegistro(_ f: StackPanel) {
        let carpeta = settings.urlRegistro
        let porDefecto = SessionLogger.defaultDirectory.path
        let restaurar = boton(L("Volver a la predeterminada (~/Documents/netdeck-logs)"), id: "Registro_Restaurar") { [weak self] in
            guard let self else { return }
            cambiar { $0.carpetaRegistros = porDefecto }
            construirSeccion()
        }
        restaurar.isEnabled = settings.carpetaRegistros != porDefecto
        apartado(L("Registro de las sesiones"), [
            interruptor(L("Grabar todas las sesiones a un archivo"), settings.grabarSesiones, id: "Registro_Auto") { $0.grabarSesiones = $1 },
            fila(AppPaths.tilde(carpeta.path), enLinea([
                boton(L("Elegir carpeta…"), id: "Registro_Elegir") { [weak self] in
                    guard let self, let carpeta = onElegirCarpetaRegistro?() else { return }
                    cambiar { $0.carpetaRegistros = carpeta.path }
                    construirSeccion()
                },
                boton(L("Abrir"), id: "Registro_AbrirCarpeta") { [weak self] in
                    AppPaths.ensure(carpeta)
                    self?.onAbrirRegistro?(carpeta)
                },
            ])),
            restaurar,
        ], pie: L("Texto limpio: sin colores y con los paginadores borrados, en CARPETA/AAAA-MM-DD/sesión_HH-MM-SS.log. ")
            + L("Mientras graba sale ● REC en la esquina; clic derecho en una pestaña para grabar o parar sólo esa."), en: f)
        let activos = registrosActivos?() ?? []
        var filas: [FrameworkElement] = []
        if activos.isEmpty { filas.append(nota(L("Ninguna pestaña grabando"))) }
        for (titulo, archivo, parar) in activos {
            filas.append(fila("● \(titulo)", enLinea([
                boton(L("Abrir"), id: "Registro_Abrir") { [weak self] in self?.onAbrirRegistro?(archivo) },
                boton(L("Parar"), id: "Registro_Parar") { [weak self] in
                    parar()
                    self?.construirSeccion()
                },
            ])))
        }
        apartado(L("Ahora"), filas, en: f)
        apartado(L("Depuración"), [
            interruptor(L("Registro de depuración"), settings.depuracion, id: "Registro_Depuracion") { $0.depuracion = $1 },
            fila(AppPaths.tilde(DebugLog.file.path), boton(L("Abrir"), id: "Registro_AbrirDepuracion") { [weak self] in
                DebugLog.flush()
                self?.onAbrirRegistro?(DebugLog.file)
            }),
        ], pie: L("Qué hace la app (pestañas, saltos, MultiExec, decisiones de contraseña…), nunca contraseñas."), en: f)
    }

    // MARK: - Terminal

    private func seccionTerminal(_ f: StackPanel) {
        let cantidades = TerminalHistory.options.contains(settings.scrollback)
            ? TerminalHistory.options : [settings.scrollback] + TerminalHistory.options
        apartado(L("Historial"), [
            fila(L("Líneas guardadas por pestaña"),
                 selector(cantidades.map { (String($0), TerminalHistory.label($0)) }, String(settings.scrollback)) {
                     $0.scrollback = TerminalHistory.lines($1)
                 }, id: "Ajustes_Historial"),
        ] + (TerminalHistory.mayBeSlow(settings.scrollback) ? [nota("\u{26A0} " + TerminalHistory.warning(settings.scrollback))] : []),
           pie: L("Las que puedes volver a ver subiendo con la rueda o la barra. Se aplica también a las pestañas abiertas: si bajas el número, se pierden las más antiguas que no quepan."), en: f)
        apartado(L("Ratón"), [
            interruptor(L("Copiar al seleccionar"), settings.copiarAlSeleccionar, id: "Ajustes_CopiarSeleccion") {
                $0.copiarAlSeleccionar = $1
            },
            interruptor(L("Pegar con clic derecho"), settings.pegarClicDerecho, id: "Ajustes_PegarClicDerecho") {
                $0.pegarClicDerecho = $1
            },
            nota(L("Como en PuTTY o SecureCRT. El clic derecho pega igual que Ctrl+May\u{00FA}s+V.")),
        ], en: f)
        apartado(L("Pantalla dividida"), [
            fila(L("Con dos paneles, ponerlos"), selector([("lado", L("Uno al lado del otro")), ("apilada", L("Uno encima del otro"))],
                                                         settings.divisionApilada ? "apilada" : "lado") { $0.divisionApilada = $1 == "apilada" },
                 id: "Ajustes_Orientacion"),
        ], pie: L("El botón «Pantalla dividida» de la barra de arriba enseña dos o más pestañas a la vez en la misma ventana, por ejemplo para comparar dos equipos. Aquí eliges cómo se colocan cuando son dos."), en: f)
        let tema = settings.temaPersonalizado() ?? estilo.tema
        var opciones: [(valor: String, texto: String)] = [
            (ScreenFilter.automatic, L("Autom\u{00E1}tico: el del tema (\((tema.screenFilter ?? .none).name))")),
        ]
        opciones += ScreenFilter.allCases.map { ($0.rawValue, $0.name) }
        apartado(L("Filtro de pantalla"), [
            interruptor(L("Filtro encima del terminal"), settings.filtroActivo, id: "Ajustes_FiltroActivo") { $0.filtroActivo = $1 },
            fila(L("Filtro"), selector(opciones, settings.filtro) { $0.filtro = $1 }, id: "Ajustes_Filtro"),
            deslizador(L("Intensidad"), rango: ScreenFilter.intensityRange, paso: 0.05, valor: settings.intensidad,
                       id: "Ajustes_Intensidad", formato: { L("\(Int(($0 * 100).rounded())) %") }) { $0.intensidad = $1 },
            nota(L("L\u{00ED}neas de barrido, rejilla de p\u{00ED}xeles o resplandor encima del texto, como en una pantalla antigua. \u{00AB}Autom\u{00E1}tico\u{00BB} usa el del tema.")),
        ], en: f)
        let umbrales: [(valor: String, texto: String)] = PasteReview.thresholds.map {
            (String($0), $0 == 1 ? L("1 l\u{00ED}nea") : L("\(String($0)) l\u{00ED}neas"))
        }
        apartado(L("Pegar"), [
            interruptor(L("Revisar antes de pegar"), settings.revisarPegado, id: "Ajustes_RevisarPegado") { $0.revisarPegado = $1 },
            fila(L("Si tiene m\u{00E1}s de"), selector(umbrales, String(settings.umbralPegado), ancho: 140) {
                $0.umbralPegado = Int($1) ?? PasteReview.defaultThreshold
            }, id: "Ajustes_UmbralPegado"),
            nota(L("Con Ctrl+May\u{00FA}s+V, \u{00AB}Pegar\u{00BB} o el clic derecho, sale una ventana con el texto si pasa de ese n\u{00FA}mero de l\u{00ED}neas o lleva \u{00F3}rdenes peligrosas (reload, clear ip bgp\u{2026}). S\u{00F3}lo pregunta: al aceptar se pega entero y de golpe. Apagado, nunca sale, ni con \u{00F3}rdenes peligrosas.")),
        ], en: f)
    }

    // MARK: - General

    private func seccionGeneral(_ f: StackPanel) {
        // no verificado en Windows: el catálogo (ids, orden y títulos) es el del núcleo, el mismo que pinta el Mac
        apartado(L("Barra superior"), ToolbarLayout.catalog.map { boton in
            interruptor(boton.title, settings.barra.isVisible(boton), id: "Barra_\(boton.rawValue)") { ajustes, mostrar in
                ajustes.barra.setVisible(boton, mostrar)
            }
        } + [nota(L("El botón «+», Ajustes y los controles de acciones activas siempre permanecen visibles."))], en: f)
        apartado(L("Idioma"), [
            fila(L("Idioma de la interfaz"), segmentos(Idioma.allCases.map { ($0.rawValue, $0.nombre) }, Idioma.actual.rawValue,
                                                        id: "Ajustes_Idioma") { valor in
                guard let elegido = Idioma(rawValue: valor) else { return }
                Idioma.actual = elegido
                UserDefaults.standard.set(elegido.rawValue, forKey: Idioma.clave)
                UserDefaults.standard.synchronize()
            }),
            nota(L("El idioma se aplica del todo al volver a abrir la app.")),
        ], en: f)
        let perfiles = (grupos?() ?? []).flatMap { $0.1 }
        let ruta = rutaSesiones?() ?? ""
        apartado(L("Sesiones"), [
            fila(L("ssh_config: \(ruta)"), enLinea([
                boton(L("Mostrar en el Explorador"), id: "Ajustes_MostrarSesiones") { [weak self] in self?.onRevealSessions?() },
                boton(L("Recargar"), id: "Ajustes_RecargarSesiones") { [weak self] in self?.onReloadSessions?() },
            ])),
            nota(L("\(perfiles.count) sesiones \u{00B7} anotaciones: # @grupo, # @clave, # @clave-grupo, # @desc, # @telnet")),
        ], en: f)
        var inicio: [(valor: String, texto: String)] = [("", L("(ninguna)"))]
        if !settings.sesionInicio.isEmpty, !perfiles.contains(where: { $0.name == settings.sesionInicio }) {
            inicio.append((settings.sesionInicio, L("\(settings.sesionInicio) (ya no existe)")))
        }
        inicio += perfiles.map { ($0.name, $0.name) }
        apartado(L("Al arrancar"), [
            fila(L("Sesi\u{00F3}n de inicio"), selector(inicio, settings.sesionInicio) { $0.sesionInicio = $1 }, id: "Ajustes_SesionInicio"),
            interruptor(L("Abrir una terminal local al arrancar si no hay otras pesta\u{00F1}as"), settings.terminalLocalInicio,
                        id: "Ajustes_TerminalLocalInicio") { $0.terminalLocalInicio = $1 },
            nota(L("La terminal local también se abre con Ctrl+Mayús+T o con el botón de terminal de la barra.")),
        ], en: f)
        let estado = nota(estadoActualizacion)
        AutomationProperties.setAutomationId(estado, "Ajustes_EstadoActualizacion")
        updateText = estado
        apartado(L("Actualizaciones"), [
            interruptor(L("Buscar versiones nuevas autom\u{00E1}ticamente (una vez al d\u{00ED}a)"), settings.buscarActualizaciones,
                        id: "Ajustes_BuscarActualizaciones") { $0.buscarActualizaciones = $1 },
            fila(L("Versi\u{00F3}n \(UpdateChecker.currentVersion)"),
                 boton(L("Buscar ahora"), id: "Ajustes_Actualizaciones") { [weak self] in self?.onCheckUpdates?() }),
            estado,
        ], en: f)
        apartado(L("Conexiones"), [
            interruptor(L("Enviar el idioma de Windows a los servidores (LANG, LC_*)"), settings.enviarIdioma,
                        id: "Ajustes_EnviarIdioma") { $0.enviarIdioma = $1 },
            nota(L("Desactivado, los servidores usan su propio idioma y no salen avisos como \u{00AB}setlocale: LC_CTYPE\u{00BB}. Se aplica a las conexiones nuevas.")),
        ], en: f)
        apartado(L("Ventana"), [
            interruptor(L("Mostrar la lista de sesiones"), settings.listaSesiones, id: "Ajustes_ListaSesiones") { $0.listaSesiones = $1 },
        ], en: f)
    }
}
