import Foundation
import Testing
@testable import NetDeckCore

/// «Importar tema…» con un .json de NyaTerm, y lo que dicen los editores de colores.
@Suite struct NyaTermThemeTests {
    static let json = """
        {"id": "custom-1", "name": "GitHub Dark Custom", "label": "GitHub", "colors": {
          "bg": "#0c0a09", "bgPanel": "#0c0a09", "bgTerminal": "#0d1117", "bgHover": "#1c1917", "text": "#fafaf9",
          "textMuted": "#8b949e", "primary": "#3b82f6", "onPrimary": "#0d1117", "danger": "#ff7b72",
          "success": "#3fb950", "accent": "#58a6ff", "shadow": "rgb(1 4 9 / 0.45)",
          "terminal": {"background": "#0c0a09", "foreground": "#fafaf9", "cursor": "#c9d1d9",
            "selectionBackground": "#264f78", "findMatchBackground": "rgba(210, 153, 34, 0.35)",
            "black": "#484f58", "red": "#ff7b72", "green": "#3fb950", "yellow": "#d29922", "blue": "#58a6ff",
            "magenta": "#bc8cff", "cyan": "#39c5cf", "white": "#b1bac4", "brightBlack": "#8b949e",
            "brightRed": "#ffa198", "brightGreen": "#3fb950", "brightYellow": "#e3b341", "brightBlue": "#79c0ff",
            "brightMagenta": "#d2a8ff", "brightCyan": "#56d4dd", "brightWhite": "#f0f6fc"}}}
        """

    @Test func seImportaYSeVuelveALeer() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("nyaterm-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("tema.JSON")
        try Self.json.write(to: file, atomically: true, encoding: .utf8)
        let lib = ThemeLibrary(appDirectory: nil, importDirectory: dir.appendingPathComponent("temas"), netdeckDirectory: nil)
        let t = try lib.importTheme(file: file)
        try lib.importTheme(file: file)                              // (otra vez: sustituye al suyo)
        #expect(lib.all().count { $0.source == .imported } == 1)
        #expect(lib.theme(id: "nyaterm-github-dark-custom") == t)
        #expect(t.name == "GitHub Dark Custom" && t.summary == "Importado de NyaTerm" && !t.glows)
        #expect(t.background == RGB(hex: "#0c0a09") && t.text == RGB(hex: "#fafaf9") && t.tab == RGB(hex: "#3b82f6"))
        #expect(t.cursor == RGB(hex: "#c9d1d9") && t.selection == RGB(hex: "#264f78"))
        #expect(t.ansi[1] == RGB(hex: "#ff7b72") && t.ansi[15] == RGB(hex: "#f0f6fc"))
        #expect(ThemeOverrides.contrastWarnings(t).isEmpty)
    }

    @Test func loQueNoValeSeRechaza() throws {
        #expect(throws: NyaTermTheme.ImportError.notATheme) { try NyaTermTheme.convert(Data("[1, 2]".utf8)) }
        #expect(throws: NyaTermTheme.ImportError.notATheme) { try NyaTermTheme.convert(Data("{\"name\": \"x\"}".utf8)) }
        // un nombre con salto de línea metería claves en el .tema
        let mal = Self.json.replacingOccurrences(of: "GitHub Dark Custom", with: "x\\nfondo = #ffffff")
        #expect(throws: ThemeLibrary.SaveError.badName) { try NyaTermTheme.convert(Data(mal.utf8)) }
        let sinTexto = Self.json.replacingOccurrences(of: "\"success\": \"#3fb950\"", with: "\"success\": \"verde\"")
        let r = try NyaTermTheme.convert(Data(sinTexto.utf8))
        #expect(throws: Theme.ParseError.badColor("bien")) { try Theme(id: r.id, text: r.tema) }
    }

    @Test func losEditoresDicenQuePintaCadaColor() throws {
        #expect(Set(ThemeOverrides.uses.keys) == Set(ThemeOverrides.colorKeys))
        #expect(ThemeOverrides.ansiName(1) == L("rojo") && ThemeOverrides.ansiName(9) == L("\(L("rojo")) intenso"))
        let rules = try HighlightConfig(contentsOf: HighlightTests.rulesFile).rules
        let yellow = HighlightStyle.uses(of: "yellow", in: rules)
        #expect(yellow.hasPrefix("Interfaces, Puertos Nokia SR-OS, Prompt Linux"), "\(yellow)")
        #expect(HighlightStyle.uses(of: "magenta", in: rules).contains("Interfaces lógicas"))
        #expect(HighlightStyle.uses(of: "cyan", in: []).isEmpty)
    }
}

/// Color propio de un botón: «[#rrggbb]» detrás del nombre (y de la tecla), ida y vuelta, y sin él, el de su modo.
@Suite struct ColorBotonesTests {
    @Test func seLeeYSeEscribe() {
        let f = ButtonFile(text: """
            Cisco :: run :: Interfaces [F5] [#ff2e88] :: show ip interface brief
            Cisco :: run :: Rutas [#00FF00] [F6] :: show ip route
            Cisco :: type :: Interfaz :: show interfaces {{interfaz}}
            """)
        #expect(f.problems.isEmpty)
        #expect(f.buttons.map(\.name) == ["Interfaces", "Rutas", "Interfaz"])
        #expect(f.buttons.map(\.hotkey) == ["F5", "F6", nil])
        #expect(f.buttons.map(\.color) == [RGB(hex: "#ff2e88"), RGB(hex: "#00ff00"), nil])
        let again = ButtonFile(text: f.render())
        #expect(again.buttons == f.buttons)
        let t = Theme.builtIn
        #expect(f.buttons[0].tint(in: t) == RGB(hex: "#ff2e88") && f.buttons[2].tint(in: t) == t.accent)
        var g = f
        let copy = g.duplicateButton(f.buttons[0].id)
        #expect(g.buttons.first { $0.id == copy }?.color == RGB(hex: "#ff2e88"))
    }

    @Test func elTemaDeIvanEstaEnElCatalogo() throws {
        let catalog = HighlightTests.rulesFile.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Temas")
        let t = try Theme(contentsOf: catalog.appendingPathComponent("4cayetanus.tema"))
        #expect(t.name == "4Cayetanus" && t.summary == "Para ivan con todo el cariño" && t.group == "Sobrias")
        #expect(ThemeOverrides.contrastWarnings(t).isEmpty)
    }
}
