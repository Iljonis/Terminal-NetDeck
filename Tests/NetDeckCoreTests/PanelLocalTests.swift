import Foundation
import Testing
@testable import NetDeckCore

/// El panel local del explorador de dos paneles: las carpetas de este equipo como un `RemoteFileSystem`, los nombres
/// repetidos al copiar y la copia entre los dos paneles.
@Suite struct PanelLocalTests {
    #if os(Windows)
    private let win = true
    #else
    private let win = false
    #endif

    /// Una carpeta temporal nueva, con su ruta del explorador («/C:/…» en Windows).
    private func carpeta() throws -> String {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("netdeck-local-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return LocalFileSystem.virtual(d.resolvingSymlinksInPath().path, windows: win)
    }

    /// La ruta de este equipo para una del explorador.
    private func n(_ ruta: String) -> String { LocalFileSystem.native(ruta, windows: win) ?? ruta }

    private func escribir(_ texto: String, _ ruta: String) throws {
        try Data(texto.utf8).write(to: URL(fileURLWithPath: n(ruta)))
    }

    private func leer(_ ruta: String) throws -> String { try String(contentsOfFile: n(ruta), encoding: .utf8) }

    private func crearCarpeta(_ ruta: String) throws {
        try FileManager.default.createDirectory(atPath: n(ruta), withIntermediateDirectories: true)
    }

    // MARK: rutas

    @Test func rutasDeWindowsConUnidades() {
        #expect(LocalFileSystem.native("/", windows: true) == nil)              // («Este equipo»: las unidades)
        #expect(LocalFileSystem.native("/C:", windows: true) == "C:\\")
        #expect(LocalFileSystem.native("/C:/Users/tu.usuario", windows: true) == "C:\\Users\\tu.usuario")
        #expect(LocalFileSystem.virtual("C:\\Users\\tu.usuario", windows: true) == "/C:/Users/tu.usuario")
        #expect(LocalFileSystem.virtual("C:\\", windows: true) == "/C:")
        #expect(LocalFileSystem.virtual("/C:/Users", windows: true) == "/C:/Users")   // (la de `URL.path` en Windows)
        #expect(RemotePath.breadcrumbs("/C:/Users").map(\.path) == ["/", "/C:", "/C:/Users"])
        #expect(RemotePath.parent("/C:") == "/")
    }

    @Test func rutasDelMacTalCual() {
        #expect(LocalFileSystem.native("/Users/tu.usuario", windows: false) == "/Users/tu.usuario")
        #expect(LocalFileSystem.virtual("/Users/tu.usuario", windows: false) == "/Users/tu.usuario")
        #expect(LocalFileSystem.native("/", windows: false) == "/")
    }

    @Test func nombresQueWindowsNoAdmite() {
        for malo in ["a:b", "con", "NUL.txt", "com1", "punto.", "espacio ", "a|b", "a?b", "a\\b", "x\u{1}y"] {
            #expect(!LocalFileSystem.isValidName(malo, windows: true), "\(malo)")
        }
        for bueno in ["core-01.cfg", "console.log", "a b", ".ssh"] {
            #expect(LocalFileSystem.isValidName(bueno, windows: true), "\(bueno)")
        }
        #expect(LocalFileSystem.isValidName("a:b", windows: false))            // (en el Mac sí)
        #expect(!LocalFileSystem.isValidName("a/b", windows: false))
    }

    // MARK: leer y cambiar carpetas

    @Test func listaCarpetaConTiposYTamanos() async throws {
        let d = try carpeta()
        try escribir("hola", d + "/core-01.cfg")
        try crearCarpeta(d + "/sub")
        if !win { try FileManager.default.createSymbolicLink(atPath: d + "/enlace", withDestinationPath: d + "/sub") }
        try escribir("x", d + "/.oculto")
        let fs = LocalFileSystem(start: d, usesTrash: false)
        #expect(await fs.startFolder() == d)
        let lista = try await fs.list(d)
        let porNombre = Dictionary(uniqueKeysWithValues: lista.map { ($0.name, $0) })
        #expect(porNombre["core-01.cfg"]?.kind == .file && porNombre["core-01.cfg"]?.size == 4)
        #expect(porNombre["core-01.cfg"]?.path == d + "/core-01.cfg")
        #expect(porNombre["sub"]?.isDirectory == true)
        if !win {                                                               // (en Windows, crear enlaces pide permisos)
            #expect(porNombre["enlace"]?.kind == .link && porNombre["enlace"]?.linkToDirectory == true)
            #expect(RemoteListing().rows(lista).map(\.name) == ["enlace", "sub", "core-01.cfg"])
        }
        #expect(RemoteListing(showHidden: true).rows(lista).contains { $0.name == ".oculto" })
        await #expect(throws: RemoteError.self) { try await fs.list(d + "/no-existe") }
    }

    @Test func carpetaInicialQueNoExisteVaADescargas() async {
        let fs = LocalFileSystem(start: "/no/existe/\(UUID().uuidString)", usesTrash: false)
        #expect(await fs.startFolder() == LocalFileSystem.virtual(LocalFileSystem.downloadsFolder().path, windows: win))
    }

    @Test func renombrarNoPisaYBorrarSinPapeleraEnTests() async throws {
        let d = try carpeta()
        try escribir("a", d + "/a.txt")
        try escribir("b", d + "/b.txt")
        let fs = LocalFileSystem(start: d, usesTrash: false)
        await #expect(throws: RemoteError.self) { try await fs.rename(d + "/a.txt", to: d + "/b.txt") }
        #expect(try leer(d + "/b.txt") == "b")
        try await fs.makeDirectory(d + "/nueva")
        #expect(try await fs.lookup(d + "/nueva") == .directory)
        #expect(try await fs.lookup(d + "/nada") == nil)
        try escribir("c", d + "/nueva/c.txt")
        let nueva = try #require(try await fs.list(d).first { $0.name == "nueva" })
        try await RemoteOps.removeRecursively(fs, nueva)                       // (`usesTrash` false: borra de verdad)
        #expect(try await fs.lookup(d + "/nueva") == nil)
        #expect(fs.movesToTrash == false)
        #expect(LocalFileSystem(start: d).movesToTrash)                         // (en la app, a la papelera)
    }

    // MARK: nombres repetidos

    @Test func nombreLibreComoEnElFinder() {
        let ocupados: Set<String> = ["informe.txt", "informe 2.txt", "carpeta", "a.tar.gz"]
        #expect(TransferNames.free("informe.txt") { ocupados.contains($0) } == "informe 3.txt")
        #expect(TransferNames.free("carpeta") { ocupados.contains($0) } == "carpeta 2")
        #expect(TransferNames.free("a.tar.gz") { ocupados.contains($0) } == "a.tar 2.gz")
        #expect(TransferNames.free("libre.txt") { ocupados.contains($0) } == "libre.txt")
    }

    @Test func choquesSinMayusculasSiElDestinoNoLasDistingue() {
        #expect(TransferNames.clashes(["Core-01.cfg", "b"], existing: ["core-01.cfg"], caseInsensitive: true) == ["Core-01.cfg"])
        #expect(TransferNames.clashes(["Core-01.cfg", "b"], existing: ["core-01.cfg"], caseInsensitive: false).isEmpty)
    }

    @Test func planSegunLaEleccion() {
        let n = ["a.txt", "b.txt", "c"]
        let hay = ["a.txt", "c", "a 2.txt"]
        let sustituir = TransferNames.plan(n, existing: hay, choice: .replace, caseInsensitive: false)
        #expect(sustituir["a.txt"] == .some("a.txt") && sustituir["c"] == .some("c"))
        let saltar = TransferNames.plan(n, existing: hay, choice: .skip, caseInsensitive: false)
        #expect(saltar["a.txt"] == .some(nil) && saltar["b.txt"] == .some("b.txt") && saltar["c"] == .some(nil))
        let ambos = TransferNames.plan(n, existing: hay, choice: .keepBoth, caseInsensitive: false)
        #expect(ambos["a.txt"] == .some("a 3.txt") && ambos["c"] == .some("c 2") && ambos["b.txt"] == .some("b.txt"))
    }

    @Test func raizRenombradaEnLasRutasRelativas() {
        #expect(TransferNames.renamed("informe/a.txt", ["informe": "informe 2"]) == "informe 2/a.txt")
        #expect(TransferNames.renamed("informe", ["informe": "informe 2"]) == "informe 2")
        #expect(TransferNames.renamed("otro/a.txt", ["informe": "informe 2"]) == "otro/a.txt")
    }

    // MARK: copiar entre los dos paneles

    @Test func copiaCarpetaEnteraYConLasTresElecciones() async throws {
        let origen = try carpeta(), destino = try carpeta()
        try crearCarpeta(origen + "/cfg/sub")
        try escribir("uno", origen + "/cfg/core-01.cfg")
        try escribir("dos", origen + "/cfg/sub/bastion.cfg")
        try escribir("nuevo", origen + "/notas.txt")
        try escribir("viejo", destino + "/notas.txt")
        let src = LocalFileSystem(start: origen, usesTrash: false), dst = LocalFileSystem(start: destino, usesTrash: false)
        let entradas = try await src.list(origen)
        let archivos = Cuenta()

        // saltar: notas.txt se queda como estaba; la carpeta se copia entera
        var nombres = TransferNames.plan(entradas.map(\.name), existing: try await dst.list(destino).map(\.name),
                                         choice: .skip, caseInsensitive: true)
        try await TransferRun.bridge(entradas, from: src, to: dst, dir: destino, names: nombres, verify: true,
                                     report: TransferReport(fileDone: { _, _ in await archivos.add() }))
        #expect(try leer(destino + "/notas.txt") == "viejo")
        #expect(try leer(destino + "/cfg/sub/bastion.cfg") == "dos")
        #expect(await archivos.value == 2)

        // mantener los dos: «notas 2.txt»
        nombres = TransferNames.plan(["notas.txt"], existing: try await dst.list(destino).map(\.name),
                                     choice: .keepBoth, caseInsensitive: true)
        let notas = entradas.filter { $0.name == "notas.txt" }
        try await TransferRun.bridge(notas, from: src, to: dst, dir: destino, names: nombres, verify: false, report: TransferReport())
        #expect(try leer(destino + "/notas 2.txt") == "nuevo" && leer(destino + "/notas.txt") == "viejo")

        // sustituir: sin medio archivo y sin temporales
        try await TransferRun.bridge(notas, from: src, to: dst, dir: destino, verify: true, report: TransferReport())
        #expect(try leer(destino + "/notas.txt") == "nuevo")
        let quedan = try FileManager.default.contentsOfDirectory(atPath: n(destino)).sorted()
        #expect(quedan == ["cfg", "notas 2.txt", "notas.txt"])
        #expect(try leer(origen + "/notas.txt") == "nuevo")                    // (el origen, intacto)
    }

    @Test func noCopiaEncimaDeSiMismo() async throws {
        let d = try carpeta()
        try escribir("original", d + "/a.txt")
        let fs = LocalFileSystem(start: d, usesTrash: false)
        let otro = LocalFileSystem(start: d, usesTrash: false)
        let a = try await fs.list(d)
        await #expect(throws: RemoteError.self) {
            try await TransferRun.bridge(a, from: fs, to: otro, dir: d, verify: false, report: TransferReport())
        }
        #expect(try leer(d + "/a.txt") == "original")
    }

    // MARK: el separador entre los paneles

    @Test func separadorRespetaLosMinimosYElSitioQueHay() {
        let usable = 1000.0
        #expect(PaneSplit.fraction(at: 500, usable: usable) == 0.5)
        #expect(PaneSplit.fraction(at: 100, usable: usable) == PaneSplit.minLocal / usable)         // (no más estrecho)
        #expect(PaneSplit.fraction(at: 990, usable: usable) == 1 - PaneSplit.minRemote / usable)    // (ni el otro)
        #expect(PaneSplit.fraction(at: 400, usable: 500) == PaneSplit.fallback)                     // (no caben los dos)
        #expect(PaneSplit.fraction(at: .nan, usable: usable) == PaneSplit.fallback)
        #expect(PaneSplit.fraction(at: 300, usable: 0) == PaneSplit.fallback)
        #expect(PaneSplit.clamp(.infinity, usable: usable) == PaneSplit.fallback)
    }

    @Test func losMinimosDeLosDosPanelesSiempreCaben() {
        #expect(PaneSplit.minimums(usable: 1000) == (PaneSplit.minLocal, PaneSplit.minRemote))
        #expect(PaneSplit.minimums(usable: 656) == (280, 328))      // (la ventana más pequeña del Mac, con las sesiones a la vista)
        #expect(PaneSplit.minimums(usable: 475) == (237, 237))      // (la mitad de una pantalla de 1024)
        #expect(PaneSplit.minimums(usable: -35) == (0, 0))          // (aún sin medir)
        for ancho in stride(from: 0.0, through: 1500, by: 7.5) {
            let m = PaneSplit.minimums(usable: ancho)
            #expect(m.local + m.remote <= ancho)
        }
    }

    // MARK: lo recordado

    @Test func panelLocalRecordadoEnElMismoArchivo() throws {
        let url = URL(fileURLWithPath: n(try carpeta())).appendingPathComponent("panel-sftp.json")
        try #"{"version":1,"paneles":{"sesion:core-01":{"visible":true,"ancho":500}}}"#.write(to: url, atomically: true, encoding: .utf8)
        var store = SFTPPanelStore(url: url)
        #expect(store.local.visible)                                         // (archivo de antes: visible por defecto)
        #expect(store.localFolder(for: "sesion:core-01") == nil)
        try store.setLocal(visible: false)
        try store.setLocalFolder("/Users/tu.usuario/cfg", for: "sesion:core-01")
        let otra = SFTPPanelStore(url: url)
        #expect(!otra.local.visible)
        #expect(otra.localFolder(for: "sesion:core-01") == "/Users/tu.usuario/cfg")
        #expect(otra.layout(for: "sesion:core-01").width == 500)              // (lo del lateral sigue)
    }
}

private actor Cuenta {
    private(set) var value = 0
    func add() { value += 1 }
}
