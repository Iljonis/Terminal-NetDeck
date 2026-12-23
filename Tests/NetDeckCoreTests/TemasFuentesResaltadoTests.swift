import Foundation
@testable import NetDeckCore
import Testing

/// Lo común de Ajustes → Temas, Fuentes y Resaltado.
@MainActor struct TemasFuentesResaltadoTests {
    private var tema: Theme {
        var t = Theme.builtIn
        (t.fonts, t.uiFonts) = (["Rara Mono", "Buena Mono"], [])
        return t
    }

    @Test func letrasQueSePuedenElegir() {
        let hay = { (f: String) in f == "Buena Mono" }
        let terminal = tema.terminalFontOptions("Perdida", families: ["Buena Mono", "Rara Mono"], isInstalled: hay)
        #expect(terminal.map(\.value) == ["", "Perdida", "Buena Mono", "Rara Mono"])
        #expect(terminal[0].label == L("Automática: la del tema (\("Buena Mono"))") && terminal[2].label == "Buena Mono")
        #expect(terminal[1].label == L("\("Perdida") (no instalada)") && terminal[3].label == L("\("Rara Mono") (no instalada)"))
        let interfaz = tema.interfaceFontOptions("system", families: ["Buena Mono"], isInstalled: hay)
        #expect(interfaz.map(\.value) == ["", "system", "Buena Mono"])
        #expect(interfaz[0].label == L("La del tema (\("Buena Mono"))"))
        var delSistema = tema
        delSistema.uiFonts = ["sistema"]
        #expect(delSistema.interfaceFontOptions("", families: [], isInstalled: hay)[0].label == L("La del tema (\(L("letra del sistema")))"))
        #expect(tema.missingTerminalFont("", isInstalled: hay)?.family == "Rara Mono")
        #expect(tema.missingTerminalFont("Buena Mono", isInstalled: hay) == nil)
        #expect(tema.missingTerminalFont("Otra", isInstalled: hay)?.note.contains(L("la monoespaciada del sistema")) == true)
    }

    private func regla(_ nombre: String) throws -> HighlightRule {
        try HighlightRule(description: nombre, regex: #"\b(up)(down)?\b"#, styles: [0: .init(foreground: "green")])
    }

    @Test func borradorDeUnaRegla() throws {
        var nueva = HighlightRuleDraft(nil, taken: ["VLAN"])
        #expect(nueva.rows.map(\.style) == [HighlightRule.newRuleStyle] && nueva.sample == HighlightSample.text)
        #expect(nueva.nameProblem != nil && nueva.regexProblem != nil && nueva.rule == nil)
        nueva.regex = "vlan"
        nueva.name = " VLAN "
        #expect(nueva.rule != nil && nueva.saveable == nil)
        nueva.name = " VLAN 2 "
        #expect(nueva.saveable?.description == "VLAN 2")
        nueva.rows = []
        #expect(nueva.saveable == nil)

        var vieja = try HighlightRuleDraft(regla("Estados"), taken: [])
        vieja.addRow()
        vieja.addRow()
        #expect(vieja.rows.map(\.group) == [0, 1, 2])
        #expect(vieja.saveable?.styles.count == 3)
    }

    @Test func accionesDeLaLista() async throws {
        var reglas = try [regla("A"), regla("B")]
        var renombradas: [String: String] = [:]
        var error: String?
        var contestar = 1
        let host = HighlightRuleActions.Host(
            rules: { reglas }, missing: { [] },
            save: { nuevas, cambios in
                if error == nil { (reglas, renombradas) = (nuevas, cambios) }
                return error
            }, addMissing: { nil }, restore: { reglas = []; return nil }, ask: EditorAsk { _ in (contestar, "") })
        let acciones = HighlightRuleActions()
        acciones.move(1, by: -1, host)
        #expect(reglas.map(\.description) == ["B", "A"] && acciones.message.isEmpty)
        acciones.store(try regla("C"), at: 0, host)
        #expect(reglas.map(\.description) == ["C", "A"] && renombradas == ["B": "C"] && !acciones.failed)
        error = "disco lleno"
        acciones.duplicate(0, host)
        #expect(acciones.message == "✗ disco lleno" && acciones.failed && reglas.count == 2)
        error = nil
        acciones.delete(0, host)
        for _ in 0..<50 { await Task.yield() }
        #expect(reglas.count == 2)                              // (cancelado)
        contestar = 0
        acciones.delete(0, host)
        for _ in 0..<200 where reglas.count == 2 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(reglas.map(\.description) == ["A"])
    }

    @Test func coloresConNombre() throws {
        let t = Theme.builtIn
        let todos = HighlightSwatch.all(["green": t.background, "red": .white], on: t, custom: ["red": "#ffffff"], rules: [try regla("Estados (x)")])
        #expect(todos.map(\.name) == HighlightStyle.colorNames)
        let verde = try #require(todos.first { $0.name == "green" }), rojo = try #require(todos.first { $0.name == "red" })
        #expect(!verde.readable && verde.uses == "Estados" && !verde.custom)
        #expect(rojo.readable && rojo.uses.isEmpty && rojo.custom)
    }
}
