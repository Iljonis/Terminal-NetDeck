import Foundation
import Testing
@testable import NetDeckCore

@Suite struct PortableModeTests {
    @Test func conMarcadorLosDatosVanAlLadoDelEjecutable() {
        let exe = URL(fileURLWithPath: "/apps/NetDeck", isDirectory: true)
        let datos = PortableMode.dataFolder(executableDirectory: exe, fileExists: { $0 == "/apps/NetDeck/NetDeck.portable" })
        #expect(datos?.path == "/apps/NetDeck/datos")
    }

    @Test func sinMarcadorEsUnaInstalacionNormal() {
        let exe = URL(fileURLWithPath: "/Program Files/Terminal NetDeck", isDirectory: true)
        #expect(PortableMode.dataFolder(executableDirectory: exe, fileExists: { _ in false }) == nil)
    }

    @Test func soloValeElMarcadorJuntoAlEjecutable() {
        let exe = URL(fileURLWithPath: "/apps/NetDeck", isDirectory: true)
        // (uno en la carpeta de arriba o dentro de «datos» no activa el modo portable)
        let otros: Set<String> = ["/apps/NetDeck.portable", "/apps/NetDeck/datos/NetDeck.portable"]
        #expect(PortableMode.dataFolder(executableDirectory: exe, fileExists: { otros.contains($0) }) == nil)
    }

    @Test func enLaPortableLaRutaSeEnseñaDesdeDatos() {
        let datos = URL(fileURLWithPath: "/apps/NetDeck/datos", isDirectory: true)
        let marcador: (String) -> Bool = { $0 == "/apps/NetDeck/NetDeck.portable" }
        let botones = "/apps/NetDeck/datos/AppData/Roaming/Terminal NetDeck/botones.txt"
        #expect(PortableMode.shownPath(botones, home: datos, fileExists: marcador)
                == "datos/AppData/Roaming/Terminal NetDeck/botones.txt")
        #expect(PortableMode.shownPath("/Apps/netdeck/DATOS\\AppData", home: datos, fileExists: marcador) == "datos/AppData")
        #expect(PortableMode.shownPath("/apps/NetDeck/datos", home: datos, fileExists: marcador) == "datos")
        // (fuera de la carpeta de datos, aunque empiece igual)
        #expect(PortableMode.shownPath("/apps/NetDeck/datos-viejos/botones.txt", home: datos, fileExists: marcador) == nil)
        #expect(PortableMode.shownPath("/otra/botones.txt", home: datos, fileExists: marcador) == nil)
        // (una carpeta personal que se llame «datos» sin el marcador al lado no es la portable)
        #expect(PortableMode.shownPath(botones, home: datos, fileExists: { _ in false }) == nil)
    }

    @Test func conUnMarcadorRealEnDisco() throws {
        let raiz = FileManager.default.temporaryDirectory.appendingPathComponent("portable-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: raiz, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: raiz) }
        #expect(PortableMode.dataFolder(executableDirectory: raiz) == nil)
        try Data().write(to: raiz.appendingPathComponent(PortableMode.markerName))
        #expect(PortableMode.dataFolder(executableDirectory: raiz)?.lastPathComponent == PortableMode.dataFolderName)
    }

    // MARK: - ajustes de la portable (los de UserDefaults.standard iban a %LOCALAPPDATA%, fuera de «datos»)

    private static func carpetaTemporal() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ajustes-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func sinCarpetaPropiaSonLosAjustesDelSistema() {
        #expect(AppDefaults.make(portableHome: nil) === UserDefaults.standard)
        #expect(AppDefaults.make(portableHome: "") === UserDefaults.standard)
    }

    @Test func losAjustesSeGuardanEnElArchivoDeLaCarpeta() throws {
        let dir = try Self.carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("ajustes.plist")
        let a = try #require(FileDefaults(file: file))
        a.set(true, forKey: "ndAsistenteVisto")
        a.set(["Core", "Saltos"], forKey: "ndGruposPlegados")
        a.set("es", forKey: "idioma")
        a.set(5000, forKey: "scrollback")
        a.set(0.5, forKey: "opacidad")
        #expect(FileManager.default.fileExists(atPath: file.path))
        // (otra instancia, como al volver a abrir la app: lo lee del archivo)
        let b = try #require(FileDefaults(file: file))
        #expect(b.bool(forKey: "ndAsistenteVisto"))
        #expect(b.stringArray(forKey: "ndGruposPlegados") == ["Core", "Saltos"])
        #expect(b.string(forKey: "idioma") == "es")
        #expect(b.integer(forKey: "scrollback") == 5000)
        #expect(b.double(forKey: "opacidad") == 0.5)
        #expect(b.object(forKey: "no-existe") == nil && !b.bool(forKey: "no-existe"))
    }

    @Test func quitarUnaClaveLaQuitaDelArchivo() throws {
        let dir = try Self.carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("ajustes.plist")
        let a = try #require(FileDefaults(file: file))
        a.set("x", forKey: "k")
        a.removeObject(forKey: "k")
        #expect(try #require(FileDefaults(file: file)).object(forKey: "k") == nil)
    }

    @Test func lasClavesDeOtraCarpetaNoSeMezclan() throws {
        let uno = try Self.carpetaTemporal(), otro = try Self.carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: uno); try? FileManager.default.removeItem(at: otro) }
        try #require(FileDefaults(file: uno.appendingPathComponent("ajustes.plist"))).set(true, forKey: "ndAsistenteVisto")
        #expect(!(try #require(FileDefaults(file: otro.appendingPathComponent("ajustes.plist")))).bool(forKey: "ndAsistenteVisto"))
    }

    @Test func conCarpetaPropiaSeUsaSuArchivo() throws {
        let dir = try Self.carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: dir) }
        let defaults = AppDefaults.make(portableHome: dir.path, file: dir.appendingPathComponent("ajustes.plist"))
        #expect(defaults !== UserDefaults.standard)
        defaults.set("x", forKey: "k")
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("ajustes.plist").path))
    }

    @Test func laLineaDeOrdenesMandaComoEnElSistema() throws {
        let dir = try Self.carpetaTemporal()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("ajustes.plist")
        try #require(FileDefaults(file: file, arguments: [])).set("es", forKey: "idioma")
        // (la demo abre la app con «-idioma en»: gana a lo guardado, sin tocar el archivo)
        let b = try #require(FileDefaults(file: file, arguments: ["NetDeck.exe", "-idioma", "en", "-scrollback", "5000"]))
        #expect(b.string(forKey: "idioma") == "en")
        #expect(b.integer(forKey: "scrollback") == 5000)
        #expect(try #require(FileDefaults(file: file, arguments: [])).string(forKey: "idioma") == "es")
    }
}
