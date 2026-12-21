import Foundation

// Ajustes → Temas y Fuentes, lo mismo en Mac y Windows: la galería por grupos y sus etiquetas, los colores de
// «Personalizar colores», el tema claro u oscuro y el catálogo de fuentes. Las dos interfaces sólo lo pintan.

extension ThemeOverrides {
    /// El nombre de cada color de `colorKeys` en «Personalizar colores».
    public static var labels: [String: String] { [
        "fondo": L("Fondo"), "texto": L("Texto"), "acento": L("Acento"), "acento2": L("Acento 2"),
        "pestaña": L("Pestaña activa"), "selección": L("Selección"), "cursor": L("Cursor"),
    ] }

    /// Qué pinta cada color de `colorKeys`, para saber qué se está cambiando.
    public static var uses: [String: String] { [
        "fondo": L("La ventana y el terminal"), "texto": L("El texto normal del terminal y de la app"),
        "acento": L("Botones, iconos activos, bordes y reloj"),
        "acento2": L("Títulos, iconos y pestañas sin elegir"),
        "pestaña": L("La pestaña y la opción elegidas"), "selección": L("El texto seleccionado en el terminal"),
        "cursor": L("El cursor del terminal"),
    ] }

    /// Lo que no se ve en `uses`: el resaltado sale de estos colores.
    public static var usesNote: String {
        L("«Acento» también colorea las interfaces físicas en el terminal y «Acento 2», las IP, si el resaltado va con los colores del tema y no fija otros. Los demás colores del texto resaltado se eligen en Ajustes → Resaltado.")
    }

    public static var ansiNote: String {
        L("Los usan los equipos y programas que ya mandan su texto en color (ls, vi, htop…). Arriba, los normales; abajo, los intensos.")
    }

    /// El nombre estándar del color ANSI `i` (0…15), sea cual sea el que lleva: «rojo», «rojo intenso».
    public static func ansiName(_ i: Int) -> String {
        let names: [Tono] = [.negro, .rojo, .verde, .amarillo, .azul, .magenta, .cian, .blanco]
        let name = names[i % 8].nombre
        return i < 8 ? name : L("\(name) intenso")
    }

    /// El color que se ve de `key` (las de `colorKeys` y «ansi0»…«ansi15») en `t`; el fondo, opaco.
    public static func color(_ key: String, in t: Theme) -> RGB {
        if key.hasPrefix("ansi"), let i = Int(key.dropFirst(4)), t.ansi.indices.contains(i) { return t.ansi[i] }
        return switch key {
        case "fondo": t.background.opaque
        case "texto": t.text
        case "acento": t.accent
        case "acento2": t.accent2
        case "pestaña": t.tab
        case "selección": t.selection
        default: t.cursor
        }
    }

    /// Lo que se guarda en Ajustes («themeOverrides» → id del tema): nil si no queda nada a medida.
    public var stored: [String: String]? { isEmpty ? nil : dictionary }

    /// La opacidad del deslizador: la puesta a mano o la de `base`, el tema sin cambios.
    public func opacity(base: Theme) -> Double { opacity ?? base.background.a }

    /// Los avisos de contraste por clave; el fondo avisa con el del texto (es la misma pareja).
    public static func warningsByKey(_ t: Theme) -> [String: ContrastWarning] {
        var out = Dictionary(contrastWarnings(t).map { ($0.key, $0) }) { a, _ in a }
        out["fondo"] = out["texto"]
        return out
    }
}

extension ThemeLibrary {
    /// Por grupos, en el orden de `Theme.groups` y al final («») los de los demás; sin grupos vacíos.
    public static func grouped<T>(_ items: [T], group: (T) -> String) -> [(group: String, items: [T])] {
        (Theme.groups + [""]).compactMap { g in
            let these = items.filter { group($0) == g || (g.isEmpty && !Theme.groups.contains(group($0))) }
            return these.isEmpty ? nil : (g, these)
        }
    }

    /// «Importar tema…» de un archivo: lo que se dice de él («Tema «…» importado» o el archivo y el error).
    public func importReport(_ file: URL) -> String {
        do {
            let t = try importTheme(file: file)
            return L("Tema «\(t.name)» importado")
        } catch {
            return "\(file.lastPathComponent): \(error.localizedDescription)"
        }
    }

    /// La cabecera de un grupo de la galería: su nombre traducido, en mayúsculas («OTROS» para «»).
    public static func groupTitle(_ g: String) -> String { g.isEmpty ? L("OTROS") : L(nombre: g).uppercased() }
}

extension ThemeLibrary.Source {
    /// Lo que dice la tarjeta del tema: «importado», «local» y, con colores a medida, «personalizado».
    public func badge(custom: Bool) -> String? {
        let source: String? = switch self {
        case .imported: L("importado")
        case .netdeck: L("local")
        default: nil
        }
        let all = [source, custom ? L("personalizado") : nil].compactMap(\.self)
        return all.isEmpty ? nil : all.joined(separator: " · ")
    }
}

extension Theme {
    /// Todas las fuentes que recomiendan los temas, sin repetir y por orden alfabético.
    public static func fontCatalog(_ themes: [Theme]) -> [String] {
        var seen = Set<String>()
        return themes.flatMap(\.fonts).filter { seen.insert($0).inserted }.sorted()
    }

    /// El tema que toca: con «Seguir al sistema (claro / oscuro)», el oscuro o el claro según el sistema; sin él, el fijo.
    public static func chosenID(auto: Bool, dark: Bool, fixed: String, light: String, darkID: String) -> String {
        auto ? (dark ? darkID : light) : fixed
    }
}
