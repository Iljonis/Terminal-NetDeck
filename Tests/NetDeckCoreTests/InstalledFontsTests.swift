import Testing
@testable import NetDeckCore

/// Qué fuentes hay en Windows: nombres del registro (uno por estilo) y archivos de la carpeta Fonts de la app.
@Suite struct InstalledFontsTests {
    static let fuentes = InstalledFonts(
        registry: ["Consolas (TrueType)", "Consolas Bold Italic (TrueType)", "Cambria & Cambria Math (TrueType)",
                   "Courier New Bold (TrueType)", "Segoe UI Variable (TrueType)", "Cascadia Code Regular (TrueType)"],
        files: ["JetBrainsMono[wght].ttf", "IBMPlexMono-Regular.ttf", "MPLUS1Code[wght].ttf", "VT323-Regular.ttf", "NovaMono.ttf"])

    @Test func delRegistro() {
        let f = Self.fuentes
        #expect(f.contains("Consolas") && f.contains("consolas") && f.contains(" Cambria Math "))
        #expect(f.contains("Courier New") && f.contains("Segoe UI Variable") && f.contains("Cascadia Code"))
        #expect(!f.contains("Courier"))                       // («New» no es un estilo: es otra familia)
        #expect(!f.contains("Segoe UI") && !f.contains("Menlo") && !f.contains(""))
    }

    @Test func deLaCarpetaDeLaApp() {
        let f = Self.fuentes
        #expect(f.contains("JetBrains Mono") && f.contains("IBM Plex Mono") && f.contains("M PLUS 1 Code"))
        #expect(f.contains("VT323") && f.contains("Nova Mono") && !f.contains("Fira Code"))
        #expect(f.readSystem && !InstalledFonts(registry: [], files: ["NovaMono.ttf"]).readSystem)
    }
}
