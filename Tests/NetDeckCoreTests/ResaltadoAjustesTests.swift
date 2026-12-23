import Foundation
import Testing
@testable import NetDeckCore

/// Ajustes → Resaltado y Temas, lo que comparten Mac y Windows (`HighlightStore.swift`, `ThemeChoices.swift`).
@Suite struct ResaltadoAjustesTests {
    func r(_ d: String, _ re: String = "x") throws -> HighlightRule {
        try HighlightRule(description: d, regex: re, styles: [0: HighlightStyle(foreground: "red")])
    }

    static func temp() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("resaltado-\(UUID().uuidString)", isDirectory: true)
    }

    /// «Automático»: el personalizado, si no el de NetDeck y si no el de la app; los demás, el suyo.
    @Test func archivoQueToca() {
        let dir = Self.temp()
        let files = HighlightFiles(app: dir.appendingPathComponent("app.yml"), custom: dir.appendingPathComponent("mio.yml"),
                                   netdeck: dir.appendingPathComponent("chromaterm.yml"))
        #expect(files.url(.auto, exists: { _ in false }) == files.app)
        #expect(files.url(.auto, exists: { $0 == files.netdeck }) == files.netdeck)
        #expect(files.url(.auto, exists: { _ in true }) == files.custom)
        #expect(files.url(.custom, exists: { _ in false }) == files.custom)
        #expect(files.url(.netdeck) == files.netdeck && files.url(.app) == files.app)
        #expect(files.isApp(files.app) && !files.isApp(files.custom) && !files.isApp(nil))
        #expect(HighlightFiles(app: nil).url(.auto, exists: { _ in false }) == nil)
        #expect(HighlightSource(rawValue: "netdeck") == .netdeck && HighlightSource.allCases.count == 4)
    }

    /// Paleta: la del tema, o encima la del archivo sin «Con los colores del tema»; y siempre, las elegidas a mano.
    @Test func paleta() throws {
        var cfg = HighlightConfig()
        cfg.palette = ["green": RGB(1, 2, 3), "red": RGB(4, 5, 6)]
        let th = Theme.builtIn
        let delTema = cfg.palette(for: th, themeColors: true, custom: nil)
        #expect(delTema == th.highlightPalette)
        let delArchivo = cfg.palette(for: th, themeColors: false, custom: ["red": "#ff0000", "cyan": "malo"])
        #expect(delArchivo["green"] == RGB(1, 2, 3) && delArchivo["red"] == RGB(hex: "#ff0000"))
        #expect(delArchivo["cyan"] == th.highlightPalette["cyan"])
        cfg.rules = try [r("A"), r("B")]
        #expect(cfg.enabledRules(disabled: ["A", "Z"]).map(\.description) == ["B"])
    }

    /// Guardar: las de serie quitadas no se vuelven a ofrecer, una apagada renombrada sigue apagada y las apagadas
    /// que ya no están se olvidan. Con reglas que no se han podido leer, no se guarda (se perderían).
    @Test func guardarReglas() throws {
        var cfg = HighlightConfig()
        cfg.rules = try [r("A"), r("B"), r("Mía")]
        let book = try HighlightRuleBook(config: cfg, bundled: [r("A"), r("B"), r("C")], usingBundled: false,
                                         disabled: ["B", "Mía"], dismissed: [])
        let edit = try book.saving([try r("B2"), try r("Mía 2")], renamed: ["B": "B2"])
        #expect(edit.dismissed == ["A", "B"])
        #expect(edit.disabled == ["B2"])
        let back = try HighlightConfig(text: edit.yaml)
        #expect(back.rules.map(\.description) == ["B2", "Mía 2"])
        #expect(book.missingBundled.map(\.description) == ["C"])
        var roto = book
        roto.config.problems = ["X: expresión no válida"]
        #expect(throws: HighlightRuleError.unreadable(["X: expresión no válida"])) { try roto.saving([]) }
        #expect(roto.missingBundled.isEmpty)
        var deSerie = book
        deSerie.usingBundled = true
        #expect(deSerie.missingBundled.isEmpty)
    }

    /// Añadir las nuevas de serie (sin las quitadas a propósito) y restaurar (todas encendidas).
    @Test func anadirYRestaurar() throws {
        var cfg = HighlightConfig()
        cfg.rules = try [r("A")]
        let book = try HighlightRuleBook(config: cfg, bundled: [r("A"), r("B"), r("C")], usingBundled: false,
                                         disabled: ["A"], dismissed: ["C"])
        #expect(book.missingBundled.map(\.description) == ["B"])
        let edit = try book.addingMissingBundled()
        #expect(try HighlightConfig(text: edit.yaml).rules.map(\.description) == ["A", "B"])
        #expect(edit.disabled == ["A"] && edit.dismissed == ["C"])
        var sinSerie = book
        sinSerie.bundled = nil
        #expect(throws: HighlightRuleError.noBundled) { try sinSerie.addingMissingBundled() }
        #expect(HighlightRuleBook.restoring("rules:\n") == HighlightRuleEdit(yaml: "rules:\n", disabled: [], dismissed: []))
    }

    /// Duplicar con un nombre libre, subir/bajar, borrar sólo si sigue siendo la misma y editar o añadir.
    @Test func operacionesDeLaLista() throws {
        let rules = try [r("VLAN"), r("VLAN 2"), r("IP")]
        let dup = try #require(rules.duplicating(at: 0))
        #expect(dup.copy.description == "VLAN 3" && dup.rules.map(\.description) == ["VLAN", "VLAN 3", "VLAN 2", "IP"])
        #expect(rules.duplicating(at: 5) == nil)
        #expect(rules.moving(at: 2, by: -1)?.map(\.description) == ["VLAN", "IP", "VLAN 2"])
        #expect(rules.moving(at: 0, by: -1) == nil && rules.moving(at: 2, by: 1) == nil)
        #expect(rules.removing(at: 1, named: "VLAN 2")?.rules.map(\.description) == ["VLAN", "IP"])
        #expect(rules.removing(at: 1, named: "IP") == nil)
        let edited = try rules.replacing(at: 2, with: r("Direcciones IP"))
        #expect(edited.rules.map(\.description) == ["VLAN", "VLAN 2", "Direcciones IP"] && edited.renamed == ["IP": "Direcciones IP"])
        let added = try rules.replacing(at: nil, with: r("Nueva"))
        #expect(added.rules.count == 4 && added.renamed.isEmpty)
        #expect(rules.takenDescriptions(except: rules[0]) == ["VLAN 2", "IP"])
    }

    /// El editor: descripción vacía o repetida, colores por grupo (manda la primera fila), grupo libre y los grupos
    /// que se pueden elegir.
    @Test func editorDeUnaRegla() throws {
        #expect(HighlightRule.problem(description: "  ", taken: []) != nil)
        #expect(HighlightRule.problem(description: " IP ", taken: ["IP"]) != nil)
        #expect(HighlightRule.problem(description: "IP", taken: ["VLAN"]) == nil)
        let rojo = HighlightStyle(foreground: "red"), verde = HighlightStyle(foreground: "green")
        #expect(HighlightRule.styles([(1, rojo), (1, verde), (0, verde)]) == [1: rojo, 0: verde])
        #expect(HighlightRule.nextFreeGroup(used: [0, 1], groupCount: 2) == 2)
        #expect(HighlightRule.nextFreeGroup(used: [0, 1, 2], groupCount: 2) == 0)
        #expect(HighlightRule.nextFreeGroup(used: [], groupCount: 0) == 0)
        #expect(HighlightRule.groupChoices(groupCount: 1, current: 3).map(\.group) == [0, 1, 2, 3])
        let regla = try HighlightRule(description: "d", regex: "(a)(b)", styles: [2: rojo, 0: verde])
        #expect(regla.styleRows.map(\.group) == [0, 2])
    }

    /// Nombres de los colores en el selector: el que se ve y, si dos se llaman igual, el hueco.
    @Test func nombresDeColores() {
        let p = ["cyan": RGB(hex: "#00ffff")!, "dim": RGB(hex: "#00eeee")!, "red": RGB(hex: "#ff0000")!]
        #expect(HighlightStyle.shortName(nil, palette: p) == "—")
        #expect(HighlightStyle.shortName("red", palette: p) == p["red"]!.nombre)
        #expect(HighlightStyle.shortName("cyan", palette: p) == "\(p["cyan"]!.nombre) f.cyan")
        #expect(HighlightStyle.shortName("#123456", palette: p) == "#123456")
        #expect(HighlightStyle.fullName("red", palette: p) == "\(p["red"]!.nombre), f.red")
        #expect(HighlightStyle.color("#123456", palette: p) == RGB(hex: "#123456") && HighlightStyle.color(nil, palette: p) == nil)
    }

    /// La muestra en trozos: el texto entero vuelve igual y los colores, ya resueltos; sin resaltado, sin color.
    @Test func muestraEnTrozos() throws {
        let rule = try HighlightRule(description: "up", regex: #"\bup\b"#,
                                     styles: [0: HighlightStyle(foreground: "green", background: "#000000", bold: true, underline: true)])
        let h = Highlighter(rules: [rule], palette: ["green": RGB(0, 255, 0)])
        let spans = HighlightSample.spans("a up\nb", with: h, palette: ["green": RGB(0, 255, 0)])
        #expect(spans.map(\.text).joined() == "a up\nb")
        let up = try #require(spans.first { $0.text == "up" })
        #expect(up.foreground == RGB(0, 255, 0) && up.background == RGB(0, 0, 0) && up.bold && up.underline && !up.italic)
        #expect(HighlightSample.spans(HighlightSample.text, with: nil, palette: [:]).allSatisfy { $0.foreground == nil })
        #expect(HighlightSample.spans(HighlightSample.text, with: nil, palette: [:]).map(\.text).joined() == HighlightSample.text)
        #expect(HighlightSample.coloredLines(HighlightSample.text, with: h) == 3)
        let ordenada = HighlightSample.ordered(for: rule).components(separatedBy: "\n")
        #expect(ordenada.prefix(3).allSatisfy { $0.contains(" up") } && ordenada.count == 14)
    }

    /// Los fondos de la muestra para Windows: posiciones en UTF-16 del texto mostrado, cuente como cuente los saltos.
    @Test func fondosDeLaMuestra() throws {
        let rule = try HighlightRule(description: "up", regex: #"\bup\b"#,
                                     styles: [0: HighlightStyle(foreground: "green", background: "#000000")])
        let h = Highlighter(rules: [rule], palette: [:])
        let spans = HighlightSample.spans("é up\nb up", with: h, palette: [:])
        let negro = RGB(0, 0, 0)
        #expect(HighlightSample.backgrounds(spans, in: "é up\nb up").map { [$0.start, $0.length] } == [[2, 2], [7, 2]])
        #expect(HighlightSample.backgrounds(spans, in: "é up\r\nb up").map { [$0.start, $0.length] } == [[2, 2], [8, 2]])
        #expect(HighlightSample.backgrounds(spans, in: "é up\nb up").allSatisfy { $0.color == negro })
        let verde = RGB(0, 255, 0), trozo = HighlightSample.Span(text: "up", foreground: verde, background: negro)
        #expect(HighlightSample.backgrounds([trozo], in: "up").map(\.foreground) == [verde])
        #expect(HighlightSample.backgrounds(spans, in: "").isEmpty)                       // (nada que buscar: sin fondos)
        #expect(HighlightSample.backgrounds(HighlightSample.spans(HighlightSample.text, with: nil, palette: [:]),
                                            in: HighlightSample.text).isEmpty)
    }

    /// Temas: color por clave, lo que se guarda, la opacidad del deslizador y los avisos por clave.
    @Test func coloresDelTema() {
        let th = ThemeOverridesTests.glass
        #expect(ThemeOverrides.color("fondo", in: th) == th.background.opaque)
        #expect(ThemeOverrides.color("ansi3", in: th) == th.ansi[3] && ThemeOverrides.color("cursor", in: th) == th.cursor)
        #expect(Set(ThemeOverrides.labels.keys) == Set(ThemeOverrides.colorKeys))
        var o = ThemeOverrides()
        #expect(o.stored == nil && o.opacity(base: th) == th.background.a)
        o.setOpacity(0.5)
        #expect(o.stored == ["opacidad": "0.50"] && o.opacity(base: th) == 0.5)
        var malo = th
        malo.text = th.background.opaque
        let avisos = ThemeOverrides.warningsByKey(malo)
        #expect(avisos["texto"] != nil && avisos["fondo"] == avisos["texto"])
    }

    /// Galería por grupos (los de otros grupos, al final), etiquetas, fuentes y tema claro u oscuro.
    @Test func galeriaYFuentes() {
        let grupos = ThemeLibrary.grouped(["Retro", "Kawaii", "Mío", "Retro"]) { $0 }
        #expect(grupos.map(\.group) == ["Kawaii", "Retro", ""] && grupos[1].items.count == 2 && grupos[2].items == ["Mío"])
        #expect(ThemeLibrary.groupTitle("") == L("OTROS"))
        #expect(ThemeLibrary.Source.builtIn.badge(custom: false) == nil)
        #expect(ThemeLibrary.Source.imported.badge(custom: true) == L("importado") + " · " + L("personalizado"))
        #expect(ThemeLibrary.Source.netdeck.badge(custom: false) == L("local"))
        var a = Theme.builtIn, b = Theme.builtIn
        a.fonts = ["Zeta", "Alfa"]
        b.fonts = ["Alfa", "Beta"]
        #expect(Theme.fontCatalog([a, b]) == ["Alfa", "Beta", "Zeta"])
        #expect(Theme.chosenID(auto: false, dark: true, fixed: "f", light: "c", darkID: "o") == "f")
        #expect(Theme.chosenID(auto: true, dark: true, fixed: "f", light: "c", darkID: "o") == "o")
        #expect(Theme.chosenID(auto: true, dark: false, fixed: "f", light: "c", darkID: "o") == "c")
    }
}
