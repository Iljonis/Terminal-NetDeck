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
    static let tamanos = 8...36
    static let posiciones = ["arriba", "abajo", "oculta"]
    /// Resaltado encendido: la misma clave que el Mac.
    static let claveResaltado = "highlightEnabled"

    /// La del terminal; vacía, «Automática»: la del tema (`fuenteTerminal`, la que se dibuja).
    var fuente = ""
    /// El tamaño con el que se dibuja; con `tamanoAuto`, el del tema (lo pone `conTamanoDelTema`).
    var tamano = 13
    var tamanoAuto = true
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
        switch tema.interface(font: fuenteInterfaz).interfaceFont(isInstalled: Arranque.fuentesInstaladas.contains) {
        case .system: "Segoe UI Variable, Segoe UI"
        case .monospaced: "Cascadia Mono, Consolas"
        case .family(let familia): familia
        }
    }
    var interlineado = 1.0
    var filtroActivo = true
    /// Rejilla y líneas de barrido en la portada (`crtEffect` del Mac).
    var efectoCRT = true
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
    /// Dónde acaba la palabra de un doble clic.
    var separadores = WordSelection.defaultSeparators
    var contrasenaAutomatica = true
    var ofrecerGuardar = true
    var modoClaveEquipo = PasswordAutomation.Mode.suggest
    /// La contraseña con nombre de los equipos que no tienen una propia; su usuario es el habitual de cada contraseña.
    var clavePorDefecto = "" {
        didSet { usuariosClave.adopt(clavePorDefecto) }
    }
    /// El usuario habitual de cada contraseña con nombre (`CredentialUsers`, como en el Mac).
    var usuariosClave = CredentialUsers()
    var credencialPorDefecto: DefaultCredential? { usuariosClave.defaultCredential(name: clavePorDefecto) }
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
    var terminalLocalInicio = false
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

    /// Lo que hereda de aquí una sesión con ese tema propio (vacío: ninguno); del tema sale el tamaño automático.
    func heredado(tema: String) -> TerminalProfile.Inherited {
        let base = temaPersonalizado() ?? EstiloMac(tema: nil).tema
        let suyo = tema.isEmpty ? base : temaPersonalizado(tema) ?? base
        return .init(theme: base.name, font: fuenteTerminal(suyo), size: TerminalFont.size(tamanoAuto ? 0 : Double(tamano), themeSize: suyo.size),
                     lineSpacing: interlineado, scrollback: scrollback)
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

    static func cargar(_ defaults: UserDefaults = AppDefaults.shared) -> AjustesTerminal {
        var a = AjustesTerminal()
        func bool(_ clave: String, _ porDefecto: Bool) -> Bool { defaults.object(forKey: clave) as? Bool ?? porDefecto }
        a.fuente = defaults.string(forKey: "ndFuente") ?? ""
        let t = defaults.integer(forKey: "ndTamano")
        if tamanos.contains(t) { a.tamano = t }
        a.tamanoAuto = bool("ndTamanoAuto", !tamanos.contains(t))
        a.temaTerminal = defaults.string(forKey: TemasTerminal.clave) ?? EstiloMac.idPorDefecto
        a.temaAuto = bool("themeAuto", false)
        a.temaClaro = defaults.string(forKey: "themeLight") ?? a.temaClaro
        a.temaOscuro = defaults.string(forKey: "themeDark") ?? a.temaOscuro
        a.coloresTema = (defaults.dictionary(forKey: "themeOverrides") as? [String: [String: String]]) ?? [:]
        a.fuenteInterfaz = defaults.string(forKey: "uiFontFamily") ?? ""
        let interlineado = defaults.double(forKey: "ndInterlineado")
        if TerminalFont.lineSpacings.contains(interlineado) { a.interlineado = interlineado }
        a.filtroActivo = bool("ndFiltroActivo", true)
        a.efectoCRT = bool("crtEffect", true)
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
        a.separadores = defaults.string(forKey: WordSelection.key) ?? a.separadores
        a.contrasenaAutomatica = bool("sessionAutoPassword", true)
        a.ofrecerGuardar = bool("offerSaveTyped", true)
        a.modoClaveEquipo = defaults.string(forKey: "devicePasswordMode").flatMap(PasswordAutomation.Mode.init(rawValue:)) ?? .suggest
        a.clavePorDefecto = defaults.string(forKey: "defaultCredentialName") ?? ""
        // (después del nombre: `CredentialUsers.load` pasa el «Usuario exacto» de antes a ser el habitual de esa contraseña)
        a.usuariosClave = CredentialUsers.load(from: defaults)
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
        a.terminalLocalInicio = bool("ndTerminalLocalInicio", false)    // (apagada, como en el Mac: sale la portada)
        a.buscarActualizaciones = bool("ndBuscarActualizaciones", true)
        a.enviarIdioma = bool("ndEnviarIdioma", false)
        a.barra = ToolbarLayout(stored: defaults.stringArray(forKey: ToolbarLayout.storageKey))
        return a.conTamanoDelTema()
    }

    func guardar(_ defaults: UserDefaults = AppDefaults.shared) {
        defaults.set(fuente, forKey: "ndFuente")
        defaults.set(tamano, forKey: "ndTamano")
        defaults.set(tamanoAuto, forKey: "ndTamanoAuto")
        defaults.set(temaTerminal, forKey: TemasTerminal.clave)
        defaults.set(temaAuto, forKey: "themeAuto")
        defaults.set(temaClaro, forKey: "themeLight")
        defaults.set(temaOscuro, forKey: "themeDark")
        defaults.set(coloresTema, forKey: "themeOverrides")
        defaults.set(fuenteInterfaz, forKey: "uiFontFamily")
        defaults.set(interlineado, forKey: "ndInterlineado")
        defaults.set(filtroActivo, forKey: "ndFiltroActivo")
        defaults.set(efectoCRT, forKey: "crtEffect")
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
        defaults.set(separadores, forKey: WordSelection.key)
        defaults.set(contrasenaAutomatica, forKey: "sessionAutoPassword")
        defaults.set(ofrecerGuardar, forKey: "offerSaveTyped")
        defaults.set(modoClaveEquipo.rawValue, forKey: "devicePasswordMode")
        defaults.set(clavePorDefecto, forKey: "defaultCredentialName")
        defaults.set(usuariosClave.byName, forKey: CredentialUsers.storageKey)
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

/// Ajustes (`SettingsOverlay` del Mac): a la izquierda, las secciones; a la derecha, la elegida. Cada una es una
/// `SeccionAjustes` que habla con la ventana; aquí sólo se elige cuál se ve. // no verificado en Windows
@MainActor
final class PanelAjustes {
    let view = ScrollViewer()

    private static var secciones: [(id: String, titulo: String, glifo: String)] { [
        ("contrasenas", L("Contraseñas"), Glifo.llave), ("sesiones", L("Sesiones"), "\u{E977}"), ("listas", L("Listas"), Glifo.lista),
        ("temas", L("Temas"), "\u{E790}"), ("fuentes", L("Fuentes"), "\u{E8D2}"), ("resaltado", L("Resaltado"), "\u{E7E6}"),
        ("botones", L("Botones"), "\u{E8A9}"), ("registro", L("Registro"), Glifo.grabar),
        ("terminal", L("Terminal"), Glifo.terminal), ("general", L("General"), Glifo.ajustes),
    ] }
    private lazy var paginas: [String: SeccionAjustes] = [
        "contrasenas": PaginaContrasenas(app), "sesiones": app.gestorAjustes, "listas": app.listasAjustes,
        "temas": PaginaTemas(app), "fuentes": PaginaFuentes(app), "resaltado": PaginaResaltado(app),
        "botones": app.editorBotones, "registro": PaginaRegistro(app), "terminal": PaginaTerminal(app), "general": PaginaGeneral(app),
    ]

    private unowned let app: NetDeckWindows
    private let columna = Border()
    private let hueco = Grid()
    private var cerrar: BotonNeon?
    private var seccion = "contrasenas"
    private var puesta: (pagina: SeccionAjustes, vista: FrameworkElement)?
    private var saliendo = false

    /// Lo que obliga a hacerlo todo de nuevo; con lo demás basta con ponerlo al día.
    private struct Aspecto: Equatable {
        var tema = EstiloMac.actual.tema
        var letra: String
        var idioma = Idioma.actual
    }
    private var aspecto: Aspecto?

    init(_ app: NetDeckWindows) {
        self.app = app
        view.verticalScrollBarVisibility = .disabled
        view.verticalScrollMode = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.content = PiezasExplorador.enFila([(.auto, [columna]), (.star, [hueco])])
    }

    /// Al abrirse: la sección que se pide o, sin ella, la última. Si no se puede leer (ya se ha dicho), las contraseñas.
    func mostrar(_ id: String? = nil) {
        if puesta != nil { return ir(a: id ?? seccion) }
        if !abrir(id ?? seccion) { _ = abrir("contrasenas") }
    }

    /// Otra sección o, con nil, cerrar. Si la de ahora tiene cambios sin guardar, antes se pregunta.
    func ir(a id: String?) {
        guard !saliendo, id != seccion || puesta == nil else { return }
        saliendo = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            defer { saliendo = false }
            guard await puesta?.pagina.salir() != false else { return }
            if let id { _ = abrir(id) } else { app.showPanel(nil) }
        }
    }

    /// Ctrl+S.
    func guardar() { puesta?.pagina.guardar() }

    /// Tras cada cambio de los ajustes.
    func refrescar() {
        guard let puesta else { return }
        if aspecto == Aspecto(letra: app.settings.fuenteInterfaz) { return puesta.pagina.pintar() }
        puesta.pagina.vestir()
        vestir()
    }

    /// Al cerrarse la hoja: la sección ya no está (ni se arrastra en ella).
    func vaciar() {
        puesta?.vista.visibility = .collapsed
        hueco.children.clear()
        puesta = nil
    }

    private func abrir(_ id: String) -> Bool {
        guard let pagina = paginas[id], let vista = pagina.abrir() else { return false }
        vaciar()
        (seccion, puesta) = (id, (pagina, vista))
        vista.visibility = .visible
        hueco.children.append(vista)
        vestir()
        return true
    }

    /// La columna de las secciones, con el tema de ahora y la elegida.
    private func vestir() {
        let e = EstiloMac.actual, neon = e.tema.style == .neon
        aspecto = Aspecto(letra: app.settings.fuenteInterfaz)
        let titulo = EstiloMac.letra(neon ? L("AJUSTES") : L("Ajustes"), tamano: neon ? 15 : 18, peso: 800, color: neon ? e.acento : e.texto)
        if neon { titulo.characterSpacing = e.espaciado(15, 3) }
        titulo.margin = Thickness(left: 10, top: 18, right: 10, bottom: 14)
        let lista = StackPanel()
        lista.spacing = 3
        for (id, nombre, glifo) in Self.secciones { lista.children.append(fila(e, id, nombre, glifo, neon)) }
        let cerrar = BotonNeon(L("Cerrar"), glifo: Glifo.cerrar, tinte: e.tema.accent, estilo: e, id: "Ajustes_Cerrar") { [weak self] in
            self?.ir(a: nil)
        }
        cerrar.vista.margin = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        cerrar.vista.horizontalAlignment = .left
        self.cerrar = cerrar
        let nav = HojaConLista.enColumna([(titulo, false), (HojaConLista.conScroll(lista), true), (cerrar.vista, false)])
        nav.width = 200
        nav.padding = Thickness(left: 8, top: 0, right: 8, bottom: 0)
        nav.background = e.barra
        columna.child = PiezasExplorador.enFila([(.auto, [nav]), (.auto, [e.raya(vertical: true)])])
    }

    private func fila(_ e: EstiloMac, _ id: String, _ nombre: String, _ glifo: String, _ neon: Bool) -> Button {
        let elegida = id == seccion, b = Button()
        e.plano(b, fijo: elegida ? e.pestana : nil)
        let icono = EstiloMac.icono(glifo, tamano: 13, color: elegida ? e.sobrePestana : e.acento2)
        icono.width = 18
        let texto = EstiloMac.letra(nombre, tamano: 12.5, peso: elegida ? 700 : 400, color: elegida ? e.sobrePestana : e.texto)
        b.content = e.enLinea([icono, texto], separacion: 10)
        b.horizontalContentAlignment = .left
        b.cornerRadius = EstiloMac.radio(neon ? 4 : 8)
        b.padding = Thickness(left: 10, top: 7, right: 10, bottom: 7)
        AutomationProperties.setName(b, nombre)
        AutomationProperties.setItemStatus(b, elegida ? L("elegido") : "")
        AutomationProperties.setAutomationId(b, "Ajustes_Seccion_\(id)")
        b.click.addHandler { [weak self] _, _ in self?.ir(a: id) }
        return b
    }
}

// Las secciones que son un editor con su propia hoja: las mismas, sin «Cerrar».

extension GestorSesiones: SeccionAjustes {
    func abrir() -> FrameworkElement? { mostrar() ? view : nil }
    func vestir() { montar() }
    func pintar() { repintar() }
    func guardar() { atajoGuardar() }
}

extension HojaListas: SeccionAjustes {
    func abrir() -> FrameworkElement? {
        mostrar()
        return view
    }
    func vestir() { montar() }
    func guardar() { atajoGuardar() }
}

extension EditorBotones: SeccionAjustes {
    func abrir() -> FrameworkElement? {
        mostrar()
        return vista
    }
    func vestir() { montar() }
}
