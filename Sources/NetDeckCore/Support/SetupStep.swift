import Foundation

/// Los pasos del asistente de instalación de las dos apps, en su orden, con sus textos (`SetupView`, `AsistenteInicio`).
public enum SetupStep: Int, CaseIterable, Identifiable, Sendable {
    case welcome, howto, place, themes, fonts, passwords, highlight, install

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .welcome: L("Bienvenida")
        case .howto: L("Cómo funciona")
        case .place: L("Ubicación")
        case .themes: L("Temas")
        case .fonts: L("Fuentes")
        case .passwords: L("Contraseñas")
        case .highlight: L("Resaltado")
        case .install: L("Instalar")
        }
    }

    /// Lo que va debajo del título. `finished`: ya se ha pulsado «Instalar».
    public func subtitle(finished: Bool) -> String {
        switch self {
        case .welcome: L("Terminal nativo para ingenieros de red")
        case .howto: L("Tres cosas, y ya está")
        case .place: L("Dónde se instala la app")
        case .themes: L("Todos vienen con la app: pasa por encima para verlo, clic para usarlo (se cambia cuando quieras)")
        case .fonts: L("Aparte de los temas: se pueden cambiar cuando quieras en Ajustes → Fuentes")
        case .passwords: Self.passwordStore
        case .highlight: L("Colores en la salida de los equipos, como ChromaTerm")
        case .install: finished ? L("Listo") : L("Revisa y pulsa «Instalar»")
        }
    }

    private static var passwordStore: String {
        #if os(Windows)
        L("Las contraseñas se guardan cifradas en este ordenador, en el Administrador de credenciales de Windows, no en un archivo de la app.")
        #else
        L("Las contraseñas se guardan cifradas en este Mac, en el Llavero, no en un archivo de la app.")
        #endif
    }

    /// Los párrafos de la bienvenida.
    public static var intro: [String] {
        [L("Esta app sirve para entrar en tus equipos de red y servidores. Los guardas una vez y después entras con un clic, sin escribir la IP ni el usuario."),
         L("Ahora eliges cómo se ve y cómo se guardan las contraseñas. Si no sabes qué poner, pulsa «Siguiente»: lo que viene marcado funciona.")]
    }

    /// Un título con su explicación.
    public struct Note: Equatable, Sendable {
        public let title, detail: String

        public init(title: String, detail: String) { (self.title, self.detail) = (title, detail) }
    }

    /// Las tres cosas del primer día, antes de elegir nada: añadir, conectar y guardar la contraseña.
    public static var basics: [Note] {
        [Note(title: L("1. Añade un equipo"), detail: L("Pulsa «+» y escribe su IP y tu usuario.")),
         Note(title: L("2. Conecta"), detail: L("Haz clic en su nombre, a la izquierda.")),
         Note(title: L("3. Guarda la contraseña"), detail: L("La primera vez la escribes; si la guardas, la app la pone por ti."))]
    }

    /// Lo que ya había en este equipo: la carpeta de configuración (`configured`) y las sesiones leídas de `source`.
    public static func found(configured: Bool, sessions: Int, theme: String, source: String) -> [Note] {
        #if os(Windows)
        let kept = L("Se respetan las contraseñas guardadas, el ssh_config, los temas y los ajustes que ya tenías ")
        let mine = L("Sesiones de este equipo")
        #else
        let kept = L("Se respetan el Llavero, el ssh_config, los temas y los ajustes que ya tenías ")
        let mine = L("Sesiones de este Mac")
        #endif
        var out: [Note] = []
        if configured {
            out.append(Note(title: L("Configuración existente encontrada"), detail: kept + L("(\(sessions) sesiones · tema «\(theme)»).")))
        }
        if sessions > 0 {
            out.append(Note(title: mine, detail: L("\(sessions) sesiones leídas de \(source) ")
                            + L("(y lo que incluye): son las tuyas, la app no trae ninguna.")))
        }
        return out
    }

    /// El interruptor de «Contraseñas».
    public static var autoPassword: Note {
        Note(title: L("Poner mi contraseña guardada al conectar"),
             detail: L("Al abrir SSH o SFTP, usa sólo la contraseña asignada a esa sesión y a cada salto. Si falta, te la pide; Telnet se inicia a mano. ")
                 + L("No espera a otras pestañas. Si no vale, te la pide a ti (no se bloquea)."))
    }

    /// El interruptor de «Resaltado».
    public static var highlightOutput: Note {
        Note(title: L("Resaltar la salida"), detail: L("Reglas incluidas (o las tuyas): interfaces, IPs, estados, dBm, errores, prompts…"))
    }

    /// El repaso antes de «Instalar». `place`: dónde se copia la app (nil: ya está en su sitio).
    public static func summary(place: String?, theme: String, newFonts: Set<String>, sessionAuto: Bool,
                               deviceMode: PasswordAutomation.Mode, highlight: Bool) -> [Note] {
        let mode = switch deviceMode {
        case .autoType: L("ponerla sola")
        case .suggest: L("preguntarme antes")
        case .off: L("no hacer nada")
        }
        return [Note(title: L("Ubicación"), detail: place ?? L("sin copiar")),
                Note(title: L("Tema"), detail: theme),
                Note(title: L("Fuentes"), detail: newFonts.isEmpty ? L("ninguna nueva") : newFonts.sorted().joined(separator: ", ")),
                Note(title: L("Contraseñas"), detail: L("sesión \(sessionAuto ? L("automática") : L("a mano")) · equipos: \(mode)")),
                Note(title: L("Resaltado"), detail: highlight ? L("sí") : L("no"))]
    }
}

extension Theme {
    /// Las fuentes que recomienda el asistente con este tema: la suya y las de su grupo, 8 como mucho.
    public func recommendedFonts(in themes: [Theme]) -> [String] {
        var seen = Set<String>()
        return Array(([self] + themes.filter { $0.group == group && $0.id != id })
            .flatMap { $0.fonts.prefix(1) }.filter { seen.insert($0).inserted }.prefix(8))
    }

    /// La letra del terminal que se pide (`chosen` o, vacía, la oficial del tema) y la que sale de verdad (nil = la
    /// monoespaciada del sistema). Si no coinciden, falta instalar `wanted`.
    public func terminalFamily(_ chosen: String, isInstalled: (String) -> Bool) -> (wanted: String?, used: String?) {
        chosen.isEmpty ? (fonts.first, fonts.first(where: isInstalled)) : (chosen, isInstalled(chosen) ? chosen : nil)
    }
}
