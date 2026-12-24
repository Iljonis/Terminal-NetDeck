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

    #if canImport(AppKit) && canImport(SwiftTerm)
    /// El Mac aviva la negrita porque SwiftTerm lo trae así de serie y la app no lo cambia. Si esto falla al subir
    /// SwiftTerm, `CellText` ya no pinta en Windows lo mismo que el Mac.
    @MainActor @Test func elMacAvivaLaNegritaDeSerie() {
        #expect(TerminalView(frame: .zero).useBrightColors)
    }
    #endif
}
