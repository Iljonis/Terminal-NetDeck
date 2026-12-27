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

    static let deTexto: [Character] = ["\u{26A0}", "\u{26A0}\u{FE0E}", "\u{26A1}\u{FE0E}", "\u{2714}", "\u{25B6}", "\u{2600}", "\u{2139}",
                                       "\u{2B06}", "\u{1F170}"]
    static let emojis: [Character] = ["\u{26A1}", "\u{2705}", "\u{1F525}", "\u{1F6E1}", "\u{1F5A5}"]
    static let deColor: [Character] = ["\u{26A0}\u{FE0F}", "1\u{FE0F}\u{20E3}", "\u{261D}\u{1F3FD}", "\u{2764}\u{200D}\u{1F525}"]

    @Test func deQueLetraSaleCadaSigno() {
        #expect(Self.deTexto.allSatisfy { CellText.glyph($0) == .symbol })
        #expect(Self.emojis.allSatisfy { CellText.glyph($0) == .emoji })
        #expect(Self.deColor.allSatisfy { CellText.glyph($0) == .color })
        #expect((["a", "1", "©", "ñ", "─", "漢", " "] as [Character]).allSatisfy { CellText.glyph($0) == .letter })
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
        func lineas(_ s: UnderlineShape, _ bordes: [Double] = [0, 8, 16], grosor: Double = 1) -> [[[Double]]] {
            s.lines(edges: bordes, thickness: grosor).map { $0.map { [$0.x, ($0.y * 100).rounded() / 100 + 0] } }
        }
        #expect(lineas(.single) == [[[0, 0], [16, 0]]])
        #expect(lineas(.double) == [[[0, 0], [16, 0]], [[0, 2], [16, 2]]])
        #expect(lineas(.double, grosor: 2).last == [[0, 3], [16, 3]])
        // (los trazos empiezan de nuevo en cada celda y no se salen de ella)
        #expect(lineas(.dashed, [0, 5, 10]) == [[[0, 0], [2, 0]], [[4, 0], [5, 0]], [[5, 0], [7, 0]], [[9, 0], [10, 0]]])
        #expect(lineas(.dotted, [0, 8]) == [[[0, 0], [1, 0]], [[3, 0], [4, 0]], [[6, 0], [7, 0]]])
        #expect(lineas(.curly, [0, 8]) == [[[0, 0], [1, -1], [2, 0], [3, 1], [4, 0], [5, -1], [6, 0], [7, 1], [8, 0]]])
        #expect(lineas(.curly, [8, 15.2, 23]).map { [$0.first?.first, $0.last?.first] } == [[8, 15.2], [15.2, 23]])   // (sin hueco)
        #expect(lineas(.curly, []).isEmpty && lineas(.single, []).isEmpty)
        #expect(UnderlineShape.thickness(font: 0.3, scale: 1) == 1 && UnderlineShape.thickness(font: 0.78, scale: 2) == 1)
        #expect(UnderlineShape.thickness(font: 0.3, scale: 2) == 0.5)
    }

    #if canImport(AppKit) && canImport(SwiftTerm)   // (compara con lo que hace el Mac)
    /// CoreText, con una letra que no trae ninguno y con una que trae su propio «⚠» y su «⚡».
    @Test func elMacPintaIgualEsosSignos() throws {
        func letra(_ archivo: String) throws -> CTFont {
            let suyas = CTFontManagerCreateFontDescriptorsFromURL(FontFileNamesTests.incluidas.appendingPathComponent(archivo) as CFURL)
            return CTFontCreateWithFontDescriptor(try #require((suyas as? [CTFontDescriptor])?.first), 13, nil)
        }
        func enColor(_ c: Character, _ letra: CTFont) -> Bool {
            let atributos = [kCTFontAttributeName: letra] as CFDictionary
            let linea = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, String(c) as CFString, atributos))
            return (CTLineGetGlyphRuns(linea) as? [CTRun] ?? []).contains {
                (CTRunGetAttributes($0) as NSDictionary)[kCTFontAttributeName].map { "\($0)".contains("ColorEmoji") } == true
            }
        }
        let mplus = try letra("MPLUS1Code[wght].ttf"), jetbrains = try letra("JetBrainsMono[wght].ttf")
        for letra in [mplus, jetbrains] {
            #expect(Self.deTexto.filter { enColor($0, letra) }.isEmpty)
            #expect(Self.deColor.filter { !enColor($0, letra) }.isEmpty)
        }
        #expect(Self.emojis.filter { !enColor($0, mplus) }.isEmpty)
        #expect(Self.emojis.filter { !enColor($0, jetbrains) } == ["\u{26A1}"])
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
