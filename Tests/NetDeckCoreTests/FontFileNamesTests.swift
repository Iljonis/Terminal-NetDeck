#if canImport(CoreText)
import CoreText
#endif
import Foundation
import Testing
@testable import NetDeckCore

/// El nombre de familia y el subrayado leídos de un .ttf (con archivos hechos aquí, byte a byte).
@Suite struct FontFileNamesTests {
    /// Un sfnt mínimo con sólo la tabla `name` y los registros dados (plataforma, codificación, idioma, nameID, texto).
    static func fuente(_ registros: [(Int, Int, Int, Int, String)]) -> Data {
        func be16(_ v: Int) -> [UInt8] { [UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
        func be32(_ v: Int) -> [UInt8] { be16(v >> 16) + be16(v & 0xFFFF) }
        var cadenas: [UInt8] = []
        var cabeceras: [UInt8] = []
        for (plataforma, codificacion, idioma, id, texto) in registros {
            let bytes: [UInt8] = plataforma == 1 ? Array(texto.utf8) : texto.utf16.flatMap { be16(Int($0)) }
            cabeceras += be16(plataforma) + be16(codificacion) + be16(idioma) + be16(id) + be16(bytes.count) + be16(cadenas.count)
            cadenas += bytes
        }
        let tabla = be16(0) + be16(registros.count) + be16(6 + cabeceras.count) + cabeceras + cadenas
        let offset = 12 + 16
        let cabecera = be32(0x0001_0000) + be16(1) + be16(16) + be16(0) + be16(0)
        let registro = Array("name".utf8) + be32(0) + be32(offset) + be32(tabla.count)
        return Data(cabecera + registro + tabla)
    }

    /// Un sfnt con las tablas dadas, una detrás de otra.
    static func sfnt(_ tablas: [(String, [UInt8])]) -> Data {
        func be16(_ v: Int) -> [UInt8] { [UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
        func be32(_ v: Int) -> [UInt8] { be16(v >> 16) + be16(v & 0xFFFF) }
        var registros: [UInt8] = [], cuerpo: [UInt8] = []
        for (nombre, bytes) in tablas {
            registros += Array(nombre.utf8) + be32(0) + be32(12 + 16 * tablas.count + cuerpo.count) + be32(bytes.count)
            cuerpo += bytes
        }
        return Data(be32(0x0001_0000) + be16(tablas.count) + be16(0) + be16(0) + be16(0) + registros + cuerpo)
    }

    @Test func elSubrayadoEnProporcionAlTamano() throws {
        let head = [UInt8](repeating: 0, count: 18) + [0x03, 0xE8]                   // (1000 unidades por eme)
        let post = [UInt8](repeating: 0, count: 8) + [0xFF, 0x74, 0x00, 0x3C]        // (-140 y 60: IBM Plex Mono)
        let raya = try #require(FontFileNames.underline(in: Self.sfnt([("post", post), ("head", head)])))
        #expect(raya == (-0.14, 0.06))
        #expect(FontFileNames.underline(in: Self.sfnt([("post", post)])) == nil)
        #expect(FontFileNames.underline(in: Self.sfnt([("head", head), ("post", Array(post.prefix(9)))])) == nil)
    }

    /// Las letras que lleva la app de Windows.
    static let incluidas = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("windows/Desktop/Fonts")

    /// WinUI las busca por «archivo#familia»: con otra familia dentro, la negrita no saldría.
    @Test func lasNegritasIncluidasSonDeSuFamilia() throws {
        let indice = FontFileNames.index(folder: Self.incluidas)
        let aparte = indice.filter { FontFileNames.bold(of: $1) != $1 }
        #expect(Set(aparte.keys) == ["b612 mono", "courier prime", "ibm plex mono", "space mono", "ubuntu mono"])
        for (familia, archivo) in aparte {
            let suyas = try FontFileNames.families(in: Data(contentsOf: FontFileNames.bold(of: archivo)))
            #expect(suyas.map { $0.lowercased() }.contains(familia))
        }
    }

    #if canImport(CoreText)   // (compara con la letra que dibuja el Mac)
    @Test(arguments: ["IBMPlexMono-Regular.ttf", "JetBrainsMono[wght].ttf", "CourierPrime-Regular.ttf"])
    func elSubrayadoEsElDeCoreText(_ archivo: String) throws {
        let fuente = Self.incluidas.appendingPathComponent(archivo)
        let raya = try #require(FontFileNames.underline(in: Data(contentsOf: fuente)))
        let cg = try #require(CGDataProvider(url: fuente as CFURL).flatMap(CGFont.init))
        let mac = CTFontCreateWithGraphicsFont(cg, 1, nil, nil)
        #expect(abs(raya.position - CTFontGetUnderlinePosition(mac)) < 0.0001)
        #expect(abs(raya.thickness - CTFontGetUnderlineThickness(mac)) < 0.0001)
    }
    #endif

    @Test func tipograficaAntesQueLaDeSiempre() {
        let datos = Self.fuente([(3, 1, 0x409, 1, "JetBrains Mono Thin"), (3, 1, 0x409, 16, "JetBrains Mono"),
                                 (1, 0, 0, 1, "JetBrains Mono Thin")])
        #expect(FontFileNames.families(in: datos) == ["JetBrains Mono", "JetBrains Mono Thin"])
    }

    @Test func prefiereWindowsEnIngles() {
        let datos = Self.fuente([(1, 0, 0, 1, "Viejo"), (3, 1, 0x40A, 1, "Otra"), (3, 1, 0x409, 1, "Cascadia Mono")])
        #expect(FontFileNames.families(in: datos) == ["Cascadia Mono"])
    }

    @Test func soloMacRoman() {
        #expect(FontFileNames.families(in: Self.fuente([(1, 0, 0, 1, "VT323")])) == ["VT323"])
    }

    @Test func archivosQueNoSonFuentes() {
        #expect(FontFileNames.families(in: Data()).isEmpty)
        #expect(FontFileNames.families(in: Data("no es una fuente".utf8)).isEmpty)
        var cortado = Self.fuente([(3, 1, 0x409, 1, "Corta")])
        cortado.removeLast(4)
        #expect(FontFileNames.families(in: cortado).isEmpty)
    }

    @Test func indiceDeUnaCarpeta() throws {
        let carpeta = FileManager.default.temporaryDirectory.appendingPathComponent("fuentes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: carpeta) }
        try Self.fuente([(3, 1, 0x409, 1, "IBM Plex Mono")]).write(to: carpeta.appendingPathComponent("IBMPlexMono-Bold.ttf"))
        try Self.fuente([(3, 1, 0x409, 1, "IBM Plex Mono")]).write(to: carpeta.appendingPathComponent("IBMPlexMono-Regular.ttf"))
        try Self.fuente([(3, 1, 0x409, 16, "Fira Code")]).write(to: carpeta.appendingPathComponent("FiraCode[wght].ttf"))
        try Data("x".utf8).write(to: carpeta.appendingPathComponent("LEEME.txt"))
        let indice = FontFileNames.index(folder: carpeta)
        #expect(indice.count == 2)
        #expect(indice["ibm plex mono"]?.lastPathComponent == "IBMPlexMono-Regular.ttf")
        #expect(indice["fira code"]?.lastPathComponent == "FiraCode[wght].ttf")
        // la negrita: su archivo o, si es variable, el mismo
        #expect(indice.mapValues { FontFileNames.bold(of: $0).lastPathComponent }
            == ["ibm plex mono": "IBMPlexMono-Bold.ttf", "fira code": "FiraCode[wght].ttf"])
        try FileManager.default.removeItem(at: carpeta.appendingPathComponent("IBMPlexMono-Bold.ttf"))
        #expect(indice["ibm plex mono"].map(FontFileNames.bold)?.lastPathComponent == "IBMPlexMono-Regular.ttf")
    }
}
