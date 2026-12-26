#if canImport(AppKit) && canImport(SwiftTerm)
import AppKit
import SwiftTerm
#endif
import Testing
@testable import NetDeckCore

struct CellTextTests {
    @Test func laNegritaAvivaSoloLosOchoPrimerosColores() {
        #expect((0..<18).map { CellText.paletteIndex($0, bold: true) } == Array(8..<16) + Array(8..<18))
        #expect((0..<256).allSatisfy { CellText.paletteIndex($0, bold: false) == $0 })
    }

    @Test func elAtenuadoSeQuedaAMitadDeCaminoDelFondo() {
        #expect(CellText.dimmed(RGB(200, 100, 0), over: RGB(0, 50, 100)) == RGB(100, 75, 50))
    }

    static let deTexto: [Character] = ["\u{26A0}", "\u{26A0}\u{FE0E}", "\u{2714}", "\u{25B6}", "\u{2600}", "\u{2139}", "\u{2B06}", "\u{1F170}"]
    static let deColor: [Character] = ["\u{26A0}\u{FE0F}", "\u{2705}", "\u{1F525}", "\u{1F6E1}", "\u{1F5A5}", "\u{261D}\u{1F3FD}"]

    @Test func losSignosDeTextoNoSonEmoji() {
        #expect(Self.deTexto.allSatisfy(CellText.isTextSymbol))
        #expect(!Self.deColor.contains(where: CellText.isTextSymbol))
        #expect(!(["a", "1", "1\u{FE0F}\u{20E3}", "ñ", "─", "漢", " "] as [Character]).contains(where: CellText.isTextSymbol))
    }

    @Test func cadaSignoOcupaJustoSuCelda() {
        #expect(CellText.fit("ñ", advance: 7.8, slot: 7.8) == CellText.Fit())
        #expect(CellText.fit("ñ", advance: 7.81, slot: 7.8) == CellText.Fit())            // (el redondeo de medir)
        #expect(CellText.fit("ñ", advance: 0, slot: 7.8) == CellText.Fit())
        let grande = CellText.fit("\u{26A0}", advance: 15.6, slot: 7.8), chico = CellText.fit("漢", advance: 13, slot: 15.6)
        #expect(grande.scale == 0.5 && grande.gap == 0)
        #expect(chico.scale == 1 && abs(chico.gap - 2.6) < 0.0001)
        let marco = CellText.fit("─", advance: 7.5, slot: 7.8)                             // (sin hueco entre dos)
        #expect(marco.gap == 0 && abs(marco.scale - 1.04) < 0.0001)
    }

    @Test func elSubrayadoDeCadaEstilo() {
        func lineas(_ s: UnderlineShape, celdas: Int = 2, ancho: Double = 8, grosor: Double = 1) -> [[[Double]]] {
            s.lines(cells: celdas, width: ancho, thickness: grosor).map { $0.map { [$0.x, ($0.y * 100).rounded() / 100 + 0] } }
        }
        #expect(lineas(.single) == [[[0, 0], [16, 0]]])
        #expect(lineas(.double) == [[[0, 0], [16, 0]], [[0, 2], [16, 2]]])
        #expect(lineas(.double, grosor: 2).last == [[0, 3], [16, 3]])
        // (los trazos empiezan de nuevo en cada celda y no se salen de ella)
        #expect(lineas(.dashed, ancho: 5) == [[[0, 0], [2, 0]], [[4, 0], [5, 0]], [[5, 0], [7, 0]], [[9, 0], [10, 0]]])
        #expect(lineas(.dotted, celdas: 1) == [[[0, 0], [1, 0]], [[3, 0], [4, 0]], [[6, 0], [7, 0]]])
        #expect(lineas(.curly, celdas: 1) == [[[0, 0], [1, -1], [2, 0], [3, 1], [4, 0], [5, -1], [6, 0], [7, 1], [8, 0]]])
        #expect(lineas(.curly, ancho: 7.8).map { $0.last?.first } == [7.8, 15.6])           // (sin hueco entre celdas)
        #expect(UnderlineShape.thickness(font: 0.3, scale: 1) == 1 && UnderlineShape.thickness(font: 0.78, scale: 2) == 1)
        #expect(UnderlineShape.thickness(font: 0.3, scale: 2) == 0.5)
    }

    #if canImport(AppKit) && canImport(SwiftTerm)   // (compara con lo que hace el Mac)
    /// Los signos de texto salen en el Mac de una letra normal, y los emoji de verdad, de la de color.
    @Test func elMacPintaIgualEsosSignos() {
        func deColor(_ c: Character) -> Bool {
            let atributos = [kCTFontAttributeName: CTFontCreateWithName("Menlo" as CFString, 13, nil)] as CFDictionary
            let linea = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, String(c) as CFString, atributos))
            return (CTLineGetGlyphRuns(linea) as? [CTRun] ?? []).contains {
                (CTRunGetAttributes($0) as NSDictionary)[kCTFontAttributeName].map { "\($0)".contains("ColorEmoji") } == true
            }
        }
        #expect(Self.deTexto.filter(deColor).isEmpty)
        #expect(Self.deColor.filter { !deColor($0) }.isEmpty)
    }

    /// El estilo pasa de SwiftTerm al núcleo por su número (el de SGR 4:n).
    @Test func losEstilosDeSubrayadoSonLosDeSwiftTerm() {
        let estilos: [(UnderlineStyle, UnderlineShape?)] = [(.none, nil), (.single, .single), (.double, .double), (.curly, .curly),
                                                            (.dotted, .dotted), (.dashed, .dashed)]
        #expect(estilos.allSatisfy { UnderlineShape(rawValue: Int($0.rawValue)) == $1 })
    }

    /// El Mac aviva la negrita porque SwiftTerm lo trae así de serie y la app no lo cambia. Si esto falla al subir
    /// SwiftTerm, `CellText` ya no pinta en Windows lo mismo que el Mac.
    @MainActor @Test func elMacAvivaLaNegritaDeSerie() {
        #expect(TerminalView(frame: .zero).useBrightColors)
    }
    #endif
}
