#if os(Windows)
import Foundation
import Testing
import WinSDK
@testable import NetDeckCore

/// La actualización de la portable: el .zip de la release, las rutas del .zip y la sustitución de la carpeta (con un
/// .zip y un script de verdad, en una carpeta temporal; no se abre ninguna app).
@Suite struct PortableUpdateTests {
    static let repo = "Iljonis/Terminal-NetDeck"

    static func asset(_ name: String) -> [String: Any] {
        ["name": name, "browser_download_url": "https://github.com/\(repo)/releases/download/v1.3.0/\(name)"]
    }

    static func release(_ assets: [[String: Any]]) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["tag_name": "v1.3.0", "body": "", "assets": assets])
    }

    @Test func laPortableEligeSuZipYElInstaladorNo() throws {
        let data = try Self.release([Self.asset("Terminal-NetDeck-1.3.0-Setup.exe"), Self.asset("Terminal-NetDeck-1.3.0.msi"),
                                 Self.asset("Terminal-NetDeck-1.3.0-portable-x64.zip"),
                                 Self.asset("Terminal-NetDeck-1.3.0-portable-x64.zip.sha256")])
        let portable = try #require(UpdateChecker.candidate(from: data, repo: Self.repo, portable: true))
        #expect(portable.installer.lastPathComponent == "Terminal-NetDeck-1.3.0-portable-x64.zip")
        #expect(portable.checksum?.lastPathComponent == "Terminal-NetDeck-1.3.0-portable-x64.zip.sha256")
        let instalada = try #require(UpdateChecker.candidate(from: data, repo: Self.repo))
        #expect(instalada.installer.lastPathComponent == "Terminal-NetDeck-1.3.0-Setup.exe")
        // (sin .zip no se le ofrece un instalador a la portable)
        #expect(try UpdateChecker.candidate(from: Self.release([Self.asset("Terminal-NetDeck-1.3.0.msi")]), repo: Self.repo,
                                        portable: true) == nil)
    }

    @Test func soloRutasQueNoSalenDeLaCarpeta() {
        #expect(PortableUpdate.safeEntries(["Terminal-NetDeck/", "Terminal-NetDeck/NetDeckWindows.exe", "Terminal-NetDeck/Temas/a.json"]))
        #expect(!PortableUpdate.safeEntries(["../fuera.exe"]))
        #expect(!PortableUpdate.safeEntries(["a/../../fuera.exe"]))
        #expect(!PortableUpdate.safeEntries(["a\\..\\fuera.exe"]))
        #expect(!PortableUpdate.safeEntries(["/Windows/x.dll"]))
        #expect(!PortableUpdate.safeEntries(["C:/Windows/x.dll"]))
        #expect(!PortableUpdate.safeEntries([]))
    }

    @Test func elScriptEsAsciiYGuardaLosDatos() {
        // (PowerShell 5.1 lee como ANSI un .ps1 sin BOM: con un acento se rompería)
        let ascii = PortableUpdate.script.unicodeScalars.allSatisfy { $0.isASCII }
        #expect(ascii)
        for nombre in PortableUpdate.preserved { #expect(PortableUpdate.script.contains("'\(nombre)'")) }
    }

    @Test func losArgumentosLlevanLasRutasEntreComillas() throws {
        let tmp = URL(fileURLWithPath: "C:\\Temp\\con espacios")
        let p = try PortableUpdate.parameters(script: tmp.appendingPathComponent("a.ps1"), process: 42,
                                              new: tmp.appendingPathComponent("nueva"), app: tmp.appendingPathComponent("app"), open: false)
        #expect(p.contains("-Proceso 42") && p.hasSuffix("-SinAbrir") && p.contains("-ExecutionPolicy Bypass"))
        #expect(p.contains("con espacios\\a.ps1\"") && p.contains("-App \""))
        // en la raíz de una unidad, la barra final no se come la comilla
        let raiz = try PortableUpdate.parameters(script: tmp.appendingPathComponent("a.ps1"), process: 42,
                                                 new: tmp, app: URL(fileURLWithPath: "E:\\"), open: true)
        #expect(!raiz.hasSuffix("\\\""), "\(raiz)")
    }

    /// Una carpeta temporal con la app vieja en `app` y la versión nueva ya descomprimida.
    struct Montaje {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("NetDeckPortableTest-\(UUID().uuidString)")
        var app: URL { base.appendingPathComponent("NetDeck [portable]") }
        var descarga: URL { base.appendingPathComponent("descarga") }

        func escribir(_ texto: String, _ ruta: String) throws {
            let url = base.appendingPathComponent(ruta)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(texto.utf8).write(to: url)
        }

        func leer(_ ruta: String) -> String? {
            (try? Data(contentsOf: base.appendingPathComponent(ruta))).map { String(decoding: $0, as: UTF8.self) }
        }

        func existe(_ ruta: String) -> Bool { FileManager.default.fileExists(atPath: base.appendingPathComponent(ruta).path) }

        /// Comprime `nuevos` como el .zip de la release, lo prepara y lanza el script. Devuelve lo que ha apuntado.
        func actualizar(_ nuevos: [String: String], sale: Int32 = 0) throws -> String {
            let version = "Terminal-NetDeck-1.3.0-portable-x64"
            for (ruta, texto) in nuevos { try escribir(texto, "fuente/\(version)/\(ruta)") }
            try FileManager.default.createDirectory(at: descarga, withIntermediateDirectories: true)
            let zip = descarga.appendingPathComponent("\(version).zip")
            try PortableUpdate.tar(["-a", "-cf", PortableUpdate.ruta(zip), "-C",
                                    PortableUpdate.ruta(base.appendingPathComponent("fuente")), version])
            let nueva = try PortableUpdate.prepare(zip: zip)
            #expect(nueva.lastPathComponent == version)

            // Un proceso que ya ha terminado hace de «la app cerrada»
            let sistema = ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows"
            let salir = Process()
            salir.executableURL = URL(fileURLWithPath: sistema + "\\System32\\cmd.exe")
            salir.arguments = ["/c", "exit"]
            try salir.run()
            salir.waitUntilExit()

            let script = descarga.appendingPathComponent("actualizar-portable.ps1")
            try Data(PortableUpdate.script.utf8).write(to: script)
            let ps = Process()
            ps.executableURL = URL(fileURLWithPath: sistema + "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe")
            ps.arguments = ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", PortableUpdate.ruta(script),
                            "-Proceso", String(salir.processIdentifier), "-Nueva", PortableUpdate.ruta(nueva),
                            "-App", PortableUpdate.ruta(app), "-SinAbrir"]
            try ps.run()
            ps.waitUntilExit()
            let registro = leer("descarga/actualizar.log") ?? "sin registro"
            #expect(ps.terminationStatus == sale, "\(registro)")
            return registro
        }

        func borrar() { try? FileManager.default.removeItem(at: base) }
    }

    static let version130 = ["NetDeckWindows.exe": "nuevo", "NetDeck.portable": "", "Temas/tema.json": "nuevo"]

    @Test func sustituyeLaAppYNoTocaLoDeQuienLaUsa() throws {
        let m = Montaje()
        defer { m.borrar() }
        let app = "NetDeck [portable]"
        // La app actual (vieja), con la lista de lo suyo y, entre ella, rutas que no debe obedecer
        try m.escribir("viejo", "\(app)/NetDeckWindows.exe")
        try m.escribir("", "\(app)/NetDeck.portable")
        try m.escribir("viejo", "\(app)/viejo.dll")
        try m.escribir("viejo", "\(app)/Viejo/dentro.dll")
        try m.escribir("NetDeckWindows.exe\r\nviejo.dll\r\nViejo\\dentro.dll\r\n..\\fuera.txt\r\ndatos\\ssh_config\r\n",
                       "\(app)/NetDeck.files")
        // Lo de quien la usa, suelto o dentro de una carpeta de la app
        try m.escribir("mis sesiones", "\(app)/datos/ssh_config")
        try m.escribir("mis notas", "\(app)/mis-notas.txt")
        try m.escribir("registro", "\(app)/registros/core-01.log")
        try m.escribir("mi tema", "\(app)/Temas/el-mio.json")
        try m.escribir("fuera", "fuera.txt")

        let registro = try m.actualizar(Self.version130)

        #expect(registro.contains("actualizada"), "\(registro)")
        #expect(m.leer("\(app)/NetDeckWindows.exe") == "nuevo")
        #expect(m.leer("\(app)/Temas/tema.json") == "nuevo")
        #expect(!m.existe("\(app)/viejo.dll"))
        #expect(!m.existe("\(app)/Viejo"))
        #expect(m.leer("\(app)/datos/ssh_config") == "mis sesiones")
        #expect(m.leer("\(app)/mis-notas.txt") == "mis notas")
        #expect(m.leer("\(app)/registros/core-01.log") == "registro")
        #expect(m.leer("\(app)/Temas/el-mio.json") == "mi tema")
        #expect(m.leer("fuera.txt") == "fuera")
        #expect(m.existe("\(app)/NetDeck.portable"))
        #expect(!m.existe("\(app)/.actualizacion-anterior"))
    }

    @Test func siUnArchivoEstaEnUsoSeDejaComoEstabaSinBorrarNada() throws {
        let m = Montaje()
        defer { m.borrar() }
        let app = "NetDeck [portable]"
        try m.escribir("viejo", "\(app)/NetDeckWindows.exe")
        try m.escribir("", "\(app)/NetDeck.portable")
        try m.escribir("viejo", "\(app)/viejo.dll")
        try m.escribir("NetDeckWindows.exe\r\nviejo.dll\r\n", "\(app)/NetDeck.files")
        try m.escribir("mis notas", "\(app)/zz-notas.txt")

        // Abierto sin permiso de borrado: Windows no deja moverlo, cuando el ejecutable ya se ha apartado
        let ocupado = try #require(PortableUpdate.ruta(m.app.appendingPathComponent("viejo.dll")).withCString(encodedAs: UTF16.self) {
            CreateFileW($0, 0x8000_0000 /* GENERIC_READ */, 0x1 /* FILE_SHARE_READ */, nil, 3 /* OPEN_EXISTING */, 0, nil)
        })
        #expect(ocupado != INVALID_HANDLE_VALUE)
        defer { CloseHandle(ocupado) }

        let registro = try m.actualizar(Self.version130)

        #expect(registro.contains("fallo"), "\(registro)")
        #expect(m.leer("\(app)/NetDeckWindows.exe") == "viejo")
        #expect(m.existe("\(app)/viejo.dll"))
        #expect(m.leer("\(app)/zz-notas.txt") == "mis notas")
        #expect(!m.existe("\(app)/Temas/tema.json"))
        #expect(!m.existe("\(app)/.actualizacion-anterior"))
    }

    /// Con otra ventana abierta, lo apartado se puede mover pero no borrar: la copia sigue marcada como completa y la
    /// siguiente actualización, ya cerrada, la quita en vez de quedarse atascada.
    @Test func unaCopiaCompletaQueNoSePuedeBorrarNoAtascaLasSiguientes() throws {
        let m = Montaje()
        defer { m.borrar() }
        let app = "NetDeck [portable]"
        try m.escribir("viejo", "\(app)/NetDeckWindows.exe")
        try m.escribir("", "\(app)/NetDeck.portable")
        try m.escribir("", "\(app)/.actualizacion-anterior/completa")
        try m.escribir("en uso", "\(app)/.actualizacion-anterior/viejo.dll")
        let ocupado = try #require(PortableUpdate.ruta(m.app.appendingPathComponent(".actualizacion-anterior/viejo.dll"))
            .withCString(encodedAs: UTF16.self) {
                CreateFileW($0, 0x8000_0000 /* GENERIC_READ */, 0x1 /* FILE_SHARE_READ */, nil, 3 /* OPEN_EXISTING */, 0, nil)
            })
        #expect(ocupado != INVALID_HANDLE_VALUE)

        let primero = try m.actualizar(Self.version130, sale: 2)

        #expect(primero.contains("sigue en uso"), "\(primero)")
        #expect(m.leer("\(app)/NetDeckWindows.exe") == "viejo")
        #expect(m.existe("\(app)/.actualizacion-anterior/completa"))

        CloseHandle(ocupado)
        let segundo = try m.actualizar(Self.version130)

        #expect(segundo.contains("actualizada"), "\(segundo)")
        #expect(m.leer("\(app)/NetDeckWindows.exe") == "nuevo")
        #expect(!m.existe("\(app)/.actualizacion-anterior"))
    }

    @Test func unaCarpetaDondeVaUnArchivoNoSePisa() throws {
        let m = Montaje()
        defer { m.borrar() }
        let app = "NetDeck [portable]"
        try m.escribir("viejo", "\(app)/NetDeckWindows.exe")
        try m.escribir("", "\(app)/NetDeck.portable")
        try m.escribir("mío", "\(app)/zzz/mio.txt")

        let registro = try m.actualizar(Self.version130.merging(["zzz": "nuevo"]) { a, _ in a })

        #expect(registro.contains("fallo"), "\(registro)")
        #expect(m.leer("\(app)/NetDeckWindows.exe") == "viejo")
        #expect(m.leer("\(app)/zzz/mio.txt") == "mío")
        #expect(!m.existe("\(app)/.actualizacion-anterior"))
    }
}
#endif
