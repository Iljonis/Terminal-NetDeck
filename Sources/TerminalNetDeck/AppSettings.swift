import AppKit
import NetDeckCore
import Observation

/// Ajustes (UserDefaults). La primera vez se importan los de NetDeck: contraseña por defecto, modo y temática.
@MainActor @Observable
final class AppSettings {
    @ObservationIgnored private let d = UserDefaults.standard

    /// La contraseña de la SESIÓN (su propio login y sus saltos) entra sola al abrirla (askpass).
    var sessionAutoPassword: Bool { didSet { d.set(sessionAutoPassword, forKey: "sessionAutoPassword") } }
    /// Si escribes tú una contraseña y entra, ofrecer guardarla en el Llavero (como SecureCRT).
    var offerSaveTyped: Bool { didSet { d.set(offerSaveTyped, forKey: "offerSaveTyped") } }
    /// Las de los EQUIPOS a los que saltas desde una sesión («ssh equipo»): escribir sola, sugerir o nada.
    var devicePasswordMode: PasswordAutomation.Mode { didSet { d.set(devicePasswordMode.rawValue, forKey: "devicePasswordMode") } }
    var defaultCredentialName: String {
        didSet {
            d.set(defaultCredentialName, forKey: "defaultCredentialName")
            credentialUsers.adopt(defaultCredentialName)
        }
    }
    /// El usuario habitual de cada contraseña con nombre.
    var credentialUsers: CredentialUsers { didSet { d.set(credentialUsers.byName, forKey: CredentialUsers.storageKey) } }
    var themeID: String { didSet { d.set(themeID, forKey: "themeID") } }
    /// Como «tema auto» de NetDeck: uno de día y otro de noche, siguiendo al Mac.
    var themeAuto: Bool { didSet { d.set(themeAuto, forKey: "themeAuto") } }
    var themeLight: String { didSet { d.set(themeLight, forKey: "themeLight") } }
    var themeDark: String { didSet { d.set(themeDark, forKey: "themeDark") } }
    /// Colores a medida, por tema (id del tema → clave del .tema → «#rrggbb», `ThemeOverrides`): una capa encima del
    /// tema para la interfaz y el terminal; el .tema no se toca.
    var themeOverrides: [String: [String: String]] { didSet { d.set(themeOverrides, forKey: "themeOverrides") } }
    /// "" = la oficial del tema.
    var fontFamily: String { didSet { d.set(fontFamily, forKey: "fontFamily") } }
    /// 0 = el del tema; si no, dentro de `TerminalFont.sizes`.
    var fontSize: Double { didSet { d.set(fontSize, forKey: "fontSize") } }
    /// Alto de la línea (`TerminalFont.lineSpacings`; 1 = el de la fuente).
    var lineSpacing: Double { didSet { d.set(lineSpacing, forKey: "lineSpacing") } }
    /// Suavizado de la letra; sin él, el trazo es más fino (en pantallas Retina).
    var fontSmoothing: Bool { didSet { d.set(fontSmoothing, forKey: "fontSmoothing") } }
    var sshConfigPath: String { didSet { d.set(sshConfigPath, forKey: "sshConfigPath") } }
    var sidebarVisible: Bool { didSet { d.set(sidebarVisible, forKey: "sidebarVisible") } }
    /// Los botones de la barra superior ocultos (todo visible por defecto); el catálogo es el mismo que el de Windows.
    var toolbar: ToolbarLayout { didSet { d.set(toolbar.encoded, forKey: ToolbarLayout.storageKey) } }
    /// Rejilla y líneas de barrido en la portada.
    var crtEffect: Bool { didSet { d.set(crtEffect, forKey: "crtEffect") } }
    /// Letra de la interfaz: "" = la del tema, "system" = la monoespaciada del sistema, o una familia.
    var uiFontFamily: String { didSet { d.set(uiFontFamily, forKey: "uiFontFamily") } }
    /// Filtro de pantalla del terminal (1.0.0): «auto» (el del tema) o uno de `ScreenFilter`; encendido (⌥⌘F) y su
    /// intensidad (0,1…1). Lo pintan todas las pestañas de todas las ventanas: `AppModel.applyScreenFilter`.
    var screenFilter: String { didSet { d.set(screenFilter, forKey: "screenFilter") } }
    var screenFilterOn: Bool { didSet { d.set(screenFilterOn, forKey: "screenFilterOn") } }
    var screenFilterIntensity: Double { didSet { d.set(screenFilterIntensity, forKey: "screenFilterIntensity") } }

    /// (en el núcleo: los mismos valores en Windows)
    typealias HighlightSource = NetDeckCore.HighlightSource
    /// Resaltado tipo ChromaTerm de la salida.
    var highlightEnabled: Bool { didSet { d.set(highlightEnabled, forKey: "highlightEnabled") } }
    var highlightSource: HighlightSource { didSet { d.set(highlightSource.rawValue, forKey: HighlightSource.key) } }
    /// Colores del tema (true) o la paleta del propio archivo de reglas.
    var highlightThemeColors: Bool { didSet { d.set(highlightThemeColors, forKey: HighlightKeys.themeColors) } }
    /// Reglas apagadas (por su descripción).
    var highlightDisabled: Set<String> { didSet { d.set(Array(highlightDisabled), forKey: HighlightKeys.disabled) } }
    /// Colores del resaltado elegidos a mano, por tema (id del tema → nombre del color → «#rrggbb»): sólo el texto que
    /// colorea el resaltado; la interfaz sigue con los del tema. Por tema: un verde que se lee en uno oscuro no se lee
    /// en uno claro.
    var highlightColors: [String: [String: String]] { didSet { d.set(highlightColors, forKey: HighlightKeys.colors) } }
    /// Reglas de serie que se han quitado o renombrado de las propias: «Añadir las nuevas de serie» ya no las ofrece.
    var highlightDismissed: Set<String> { didSet { d.set(Array(highlightDismissed), forKey: HighlightKeys.dismissed) } }
    /// Barra de botones (como barra.conf de NetDeck): arriba, abajo u oculta; con categorías (☰ Grupo) o todos en fila.
    var buttonBar: String { didSet { d.set(buttonBar, forKey: "buttonBar") } }
    var buttonBarGrouped: Bool { didSet { d.set(buttonBarGrouped, forKey: "buttonBarGrouped") } }
    var buttonGroup: String { didSet { d.set(buttonGroup, forKey: "buttonGroup") } }
    /// Registro de cada sesión a un archivo (como NetDeck: activado) y dónde.
    var logEnabled: Bool { didSet { d.set(logEnabled, forKey: "logEnabled") } }
    var logPath: String { didSet { d.set(logPath, forKey: "logPath") } }
    var logURL: URL { URL(fileURLWithPath: AppPaths.expand(logPath), isDirectory: true) }
    /// Registro de depuración (~/Library/Logs/Terminal NetDeck/debug.log).
    var debugLog: Bool {
        didSet {
            d.set(debugLog, forKey: "debugLog")
            DebugLog.enabled = debugLog
        }
    }

    /// Idioma de la interfaz (castellano de España o inglés): se aplica al momento.
    var language: Idioma {
        didSet {
            d.set(language.rawValue, forKey: Idioma.clave)
            Idioma.actual = language
        }
    }

    /// Copias de archivos: volver a leer cada uno al acabar y comprobar que su MD5 es el del origen (antes de dejarlo
    /// con su nombre). Con destino remoto cuesta leerlo otra vez del servidor.
    var verifyTransfers: Bool { didSet { d.set(verifyTransfers, forKey: "verifyTransfers") } }

    /// Buscar versiones nuevas en segundo plano (una vez al día, en silencio).
    var autoUpdateCheck: Bool { didSet { d.set(autoUpdateCheck, forKey: "autoUpdateCheck") } }
    /// Sesión que se abre al arrancar (su nombre; "" = ninguna) y terminal local si no queda ninguna pestaña abierta.
    var startupSession: String { didSet { d.set(startupSession, forKey: "startupSession") } }
    var startupLocalTerminal: Bool { didSet { d.set(startupLocalTerminal, forKey: "startupLocalTerminal") } }

    /// Mandar el idioma del Mac (LANG, LC_*) a los servidores por ssh. Desactivado: así no salen avisos de locale en
    /// servidores Linux que no lo tienen.
    static let sendLocaleKey = "sendLocale"
    var sendLocale: Bool { didSet { d.set(sendLocale, forKey: Self.sendLocaleKey) } }

    /// Las pestañas por el mismo salto comparten su conexión (ControlMaster, 2 min tras la última): no se vuelven a
    /// autenticar en el bastión. Activado de serie; la pestaña lo lee al conectar.
    static let shareJumpKey = "shareJump"
    var shareJump: Bool { didSet { d.set(shareJump, forKey: Self.shareJumpKey) } }
    /// Dónde dejar los sockets, o nil si está desactivado (o la carpeta no es segura).
    static var jumpSharing: JumpSharing? {
        UserDefaults.standard.object(forKey: shareJumpKey) as? Bool ?? true ? JumpSharing.standard() : nil
    }

    /// El ssh_config elegido en Ajustes para pasárselo a ssh/sftp con «-F», o nil si es el ~/.ssh/config de siempre
    /// (el que ssh lee solo). La pestaña y el explorador lo leen al conectar.
    static var sshConfigFile: String? {
        guard let p = UserDefaults.standard.string(forKey: "sshConfigPath"), !p.isEmpty else { return nil }
        let path = URL(fileURLWithPath: AppPaths.expand(p)).standardizedFileURL.path
        let real = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".ssh/config").standardizedFileURL.path
        // (si no existe, ssh no arrancaría con «-F»: el de siempre, y se apunta)
        guard path != real else { return nil }
        guard FileManager.default.fileExists(atPath: path) else {
            ErrorLog.warning("sesiones", "el ssh_config de Ajustes (\(AppPaths.tilde(path))) no existe: ssh usa ~/.ssh/config")
            return nil
        }
        return path
    }

    /// Ratón como en PuTTY/SecureCRT (los dos apagados de serie): lo que seleccionas se copia solo, y el clic derecho
    /// pega (por el mismo camino que ⌘V; ⌃/⌥+clic derecho, el menú de siempre). La vista del terminal los lee al vuelo.
    static let copyOnSelectKey = "copyOnSelect"
    static let pasteOnRightClickKey = "pasteOnRightClick"
    var copyOnSelect: Bool { didSet { d.set(copyOnSelect, forKey: Self.copyOnSelectKey) } }
    var pasteOnRightClick: Bool { didSet { d.set(pasteOnRightClick, forKey: Self.pasteOnRightClickKey) } }
    /// Dónde acaba la palabra de un doble clic (`WordSelection`).
    var wordSeparators: String { didSet { d.set(wordSeparators, forKey: WordSelection.key) } }
    /// Revisar antes de pegar (⌘V, «Pegar», clic derecho) si pasa de `pasteReviewLines` líneas o lleva órdenes
    /// peligrosas (`PasteReview`). Encendido de serie, con 3.
    var pasteReview: Bool { didSet { d.set(pasteReview, forKey: "pasteReview") } }
    var pasteReviewLines: Int { didSet { d.set(pasteReviewLines, forKey: "pasteReviewLines") } }

    /// Líneas que guarda cada terminal para volver atrás (Ajustes → Terminal); también a las pestañas abiertas.
    var scrollback: Int { didSet { d.set(scrollback, forKey: TerminalHistory.key) } }

    init() {
        scrollback = TerminalHistory.current
        sendLocale = d.bool(forKey: Self.sendLocaleKey)
        shareJump = d.object(forKey: Self.shareJumpKey) as? Bool ?? true
        copyOnSelect = d.bool(forKey: Self.copyOnSelectKey)
        pasteOnRightClick = d.bool(forKey: Self.pasteOnRightClickKey)
        wordSeparators = d.string(forKey: WordSelection.key) ?? WordSelection.defaultSeparators
        pasteReview = d.object(forKey: "pasteReview") as? Bool ?? true
        pasteReviewLines = max(1, d.object(forKey: "pasteReviewLines") as? Int ?? PasteReview.defaultThreshold)
        autoUpdateCheck = d.object(forKey: "autoUpdateCheck") as? Bool ?? true
        verifyTransfers = d.object(forKey: "verifyTransfers") as? Bool ?? true
        startupSession = d.string(forKey: "startupSession") ?? ""
        startupLocalTerminal = d.object(forKey: "startupLocalTerminal") as? Bool ?? false
        language = Idioma.actual
        // (quien ya la usaba: toda 0.9 deja «configured»; los temas que nunca eligió siguen siendo los de entonces)
        let previousUser = d.object(forKey: "configured") != nil
        if !previousUser { Self.importNetDeck(into: d) }
        sessionAutoPassword = d.object(forKey: "sessionAutoPassword") as? Bool ?? true
        offerSaveTyped = d.object(forKey: "offerSaveTyped") as? Bool ?? true
        devicePasswordMode = PasswordAutomation.Mode(rawValue: d.string(forKey: "devicePasswordMode") ?? "") ?? .suggest
        defaultCredentialName = d.string(forKey: "defaultCredentialName") ?? ""
        credentialUsers = CredentialUsers.load(from: d)
        let starting = Theme.startingIDs(previousUser: previousUser)
        let themes = (fixed: d.string(forKey: "themeID") ?? starting.fixed,
                      light: d.string(forKey: "themeLight") ?? starting.light,
                      dark: d.string(forKey: "themeDark") ?? (d.string(forKey: "themeID") ?? starting.dark))
        // (se apuntan ya: en la siguiente apertura ya es «quien la usaba» y no debe pasar a los de la 0.9)
        for (key, id) in [("themeID", themes.fixed), ("themeLight", themes.light), ("themeDark", themes.dark)]
        where d.object(forKey: key) == nil { d.set(id, forKey: key) }
        themeID = themes.fixed
        themeAuto = d.object(forKey: "themeAuto") as? Bool ?? false
        themeLight = themes.light
        themeDark = themes.dark
        themeOverrides = d.dictionary(forKey: "themeOverrides") as? [String: [String: String]] ?? [:]
        fontFamily = d.string(forKey: "fontFamily") ?? ""
        fontSize = TerminalFont.setting(d.object(forKey: "fontSize") as? Double ?? 0)     // (un 1-7 de antes, a 8)
        lineSpacing = TerminalFont.lineSpacing(d.object(forKey: "lineSpacing") as? Double ?? 1)
        fontSmoothing = d.object(forKey: "fontSmoothing") as? Bool ?? true
        sshConfigPath = d.string(forKey: "sshConfigPath") ?? SessionManager.defaultConfigURL.path
        sidebarVisible = d.object(forKey: "sidebarVisible") as? Bool ?? true
        toolbar = ToolbarLayout(stored: d.stringArray(forKey: ToolbarLayout.storageKey))
        crtEffect = d.object(forKey: "crtEffect") as? Bool ?? true
        uiFontFamily = d.string(forKey: "uiFontFamily") ?? ""
        screenFilter = d.string(forKey: "screenFilter") ?? ScreenFilter.automatic
        // (con `bool`/`double`, también los que se fuerzan al arrancar: «-screenFilterIntensity 0.8» llega como texto)
        screenFilterOn = d.object(forKey: "screenFilterOn") == nil || d.bool(forKey: "screenFilterOn")
        screenFilterIntensity = d.object(forKey: "screenFilterIntensity") == nil ? ScreenFilter.defaultIntensity
            : ScreenFilter.intensity(d.double(forKey: "screenFilterIntensity"))
        highlightEnabled = d.object(forKey: "highlightEnabled") as? Bool ?? true
        highlightSource = HighlightSource(rawValue: d.string(forKey: HighlightSource.key) ?? "") ?? .auto
        highlightThemeColors = d.object(forKey: HighlightKeys.themeColors) as? Bool ?? true
        highlightDisabled = Set(d.stringArray(forKey: HighlightKeys.disabled) ?? [])
        highlightColors = d.dictionary(forKey: HighlightKeys.colors) as? [String: [String: String]] ?? [:]
        highlightDismissed = Set(d.stringArray(forKey: HighlightKeys.dismissed) ?? [])
        debugLog = d.object(forKey: "debugLog") as? Bool ?? true
        logEnabled = d.object(forKey: "logEnabled") as? Bool ?? true
        let barra = AppPaths.readConf(AppPaths.netdeck.appendingPathComponent("barra.conf"))
        buttonBar = d.string(forKey: "buttonBar") ?? (barra["posicion"] ?? "arriba")
        buttonBarGrouped = d.object(forKey: "buttonBarGrouped") as? Bool ?? (barra["estilo"] != "sin-categorias")
        buttonGroup = d.string(forKey: "buttonGroup") ?? ""
        logPath = d.string(forKey: "logPath") ?? SessionLogger.defaultDirectory.path
    }

    var defaultCredential: DefaultCredential? { credentialUsers.defaultCredential(name: defaultCredentialName) }

    var sshConfigURL: URL { URL(fileURLWithPath: AppPaths.expand(sshConfigPath)) }

    /// clave.conf (defecto, modo) y tema.conf (tema, auto_claro/auto_oscuro) de NetDeck, si está instalado.
    private static func importNetDeck(into d: UserDefaults) {
        d.set(true, forKey: "configured")
        let clave = AppPaths.readConf(AppPaths.netdeck.appendingPathComponent("clave.conf"))
        if let n = clave["defecto"], !n.isEmpty { d.set(n, forKey: "defaultCredentialName") }
        switch clave["modo"] {
        case "escribir": d.set(PasswordAutomation.Mode.autoType.rawValue, forKey: "devicePasswordMode")
        case "sugerir": d.set(PasswordAutomation.Mode.suggest.rawValue, forKey: "devicePasswordMode")
        default: break
        }
        let tema = AppPaths.readConf(AppPaths.netdeck.appendingPathComponent("tema.conf"))
        if let l = tema["auto_claro"], !l.isEmpty { d.set(l, forKey: "themeLight") }
        if let o = tema["auto_oscuro"], !o.isEmpty { d.set(o, forKey: "themeDark") }
        if var t = tema["tema"], !t.isEmpty {
            if t == "auto" {
                d.set(true, forKey: "themeAuto")
                let dark = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) != .aqua
                t = tema[dark ? "auto_oscuro" : "auto_claro"] ?? t
            }
            d.set(t, forKey: "themeID")
        }
    }
}
