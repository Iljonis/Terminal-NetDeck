import Foundation
@testable import NetDeckCore
import Testing

/// Lo que comparten los asistentes de instalación de las dos apps.
@Suite struct SetupStepTests {
    private func theme(_ id: String, _ group: String, _ fonts: [String]) -> Theme {
        var t = Theme.builtIn
        (t.id, t.group, t.fonts) = (id, group, fonts)
        return t
    }

    @Test func pasosEnSuOrden() {
        #expect(SetupStep.allCases == [.welcome, .howto, .place, .themes, .fonts, .passwords, .highlight, .install])
        #expect(SetupStep.install.subtitle(finished: true) != SetupStep.install.subtitle(finished: false))
    }

    @Test func loEncontradoSóloSaleSiLoHay() {
        #expect(SetupStep.found(configured: false, sessions: 0, theme: "Papel", source: "~/.ssh/config").isEmpty)
        #expect(SetupStep.found(configured: true, sessions: 0, theme: "Papel", source: "~/.ssh/config").count == 1)
        let todo = SetupStep.found(configured: true, sessions: 8, theme: "Papel", source: "~/.ssh/config")
        #expect(todo.count == 2)
        #expect(todo[0].detail.contains("Papel"))
        #expect(todo[1].detail.contains("8") && todo[1].detail.contains("~/.ssh/config"))
    }

    @Test func resumen() {
        let r = SetupStep.summary(place: nil, theme: "Papel", newFonts: ["Zeta Mono", "Alfa Mono"], sessionAuto: true,
                                  deviceMode: .off, highlight: false).map(\.detail)
        #expect(r.count == 5)
        #expect(r[1] == "Papel")
        #expect(r[2] == "Alfa Mono, Zeta Mono")
        #expect(r[4] == L("no"))
    }

    @Test func fuentesRecomendadas() {
        let mío = theme("a", "Uno", ["Kode Mono", "Space Mono"])
        let todos = [theme("b", "Uno", ["Fira Code"]), mío, theme("c", "Uno", ["Kode Mono"]), theme("d", "Dos", ["Menlo"])]
        #expect(mío.recommendedFonts(in: todos) == ["Kode Mono", "Fira Code"])
        let muchos = (0..<12).map { theme("x\($0)", "Uno", ["F\($0)"]) }
        #expect(mío.recommendedFonts(in: muchos).count == 8)
    }

    @Test func fuenteDelTerminal() {
        let t = theme("a", "Uno", ["Kode Mono", "Space Mono"])
        let automática = t.terminalFamily("") { $0 == "Space Mono" }
        #expect(automática.wanted == "Kode Mono" && automática.used == "Space Mono")
        let falta = t.terminalFamily("Menlo") { _ in false }
        #expect(falta.wanted == "Menlo" && falta.used == nil)
        let está = t.terminalFamily("Menlo") { _ in true }
        #expect(está.wanted == está.used)
    }
}
