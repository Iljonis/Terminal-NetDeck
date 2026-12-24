#if canImport(AppKit) && canImport(SwiftTerm)   // (la vista del Mac; los tests no llevan SwiftTerm en Windows: Package.swift)
import AppKit
import SwiftTerm
import Testing
@testable import NetDeckCore

/// El tema trae 16 colores, texto y fondo, y SwiftTerm saca de ellos los otros 240. El Mac los pinta con su vista
/// (`TerminalSession.apply(theme:font:)`) y Windows se los pide a su terminal (`PestanaTerminal.apply(palette:)`), con el
/// tema ya opaco. Aquí se hacen las mismas llamadas y tienen que salir los mismos. Si falla al subir SwiftTerm, súbelo
/// también en `windows/Desktop/Package.swift`: cada app fija su versión.
@Suite struct Colores256Tests {
    @MainActor @Test func windowsPintaLosMismosQueElMac() throws {
        let papel = try Theme(contentsOf: ThemeTests.catalog.appendingPathComponent("papel.tema")), opaco = papel.solid
        func color(_ c: RGB) -> SwiftTerm.Color {
            .init(red8: UInt16(c.r.rounded()), green8: UInt16(c.g.rounded()), blue8: UInt16(c.b.rounded()))
        }
        func nativo(_ c: RGB) -> NSColor { NSColor(srgbRed: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: c.a) }

        let vista = TerminalView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        vista.nativeBackgroundColor = nativo(papel.background)
        vista.nativeForegroundColor = nativo(papel.text)
        vista.installColors(papel.ansi.map(color))
        let mac = try #require(vista.terminalContentSnapshot(region: .rows(0..<0))).palette

        let mudo = Mudo(), windows = Terminal(delegate: mudo)
        windows.installPalette(colors: opaco.ansi.map(color))
        windows.foregroundColor = color(opaco.text)
        windows.backgroundColor = color(opaco.background)

        for (i, hex) in [16: "#1f2328", 52: "#43292a", 231: "#fbfaf7", 232: "#262a2f", 255: "#f1f0ee"] {
            let esperado = color(try #require(RGB(hex: hex)))
            #expect(mac[i] == esperado, "\(i) en el Mac")
            #expect(windows.paletteColor(index: i) == esperado, "\(i) en Windows")
        }
    }
}
#endif
