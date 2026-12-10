#if os(Windows)
import Foundation
import Testing
@testable import NetDeckCore

/// La actualización de la portable: el .zip de la release, las rutas del .zip y la sustitución de la carpeta (con un
/// .zip y un script de verdad, en una carpeta temporal; no se abre ninguna app).
@Suite struct PortableUpdateTests {
    static let repo = "Iljonis/Terminal-NetDeck"

    static func asset(_ name: String) -> [String: Any] {
        ["name": name, "browser_download_url": "https://github.com/\(repo)/releases/download/v1.3.0/\(name)"]
    }

    static func release(_ assets: [[String: Any]]) -> Data {
        try! JSONSerialization.data(withJSONObject: ["tag_name": "v1.3.0", "body": "", "assets": assets])
    }

    @Test func laPortableEligeSuZipYElInstaladorNo() throws {
        let data = Self.release([Self.asset("Terminal-NetDeck-1.3.0-Setup.exe"), Self.asset("Terminal-NetDeck-1.3.0.msi"),
                                 Self.asset("Terminal-NetDeck-1.3.0-portable-x64.zip"),
                                 Self.asset("Terminal-NetDeck-1.3.0-portable-x64.zip.sha256")])
        let portable = try #require(UpdateChecker.candidate(from: data, repo: Self.repo, portable: true))
        #expect(portable.installer.lastPathComponent == "Terminal-NetDeck-1.3.0-portable-x64.zip")
        #expect(portable.checksum?.lastPathComponent == "Terminal-NetDeck-1.3.0-portable-x64.zip.sha256")
        let instalada = try #require(UpdateChecker.candidate(from: data, repo: Self.repo))
        #expect(instalada.installer.lastPathComponent == "Terminal-NetDeck-1.3.0-Setup.exe")
        // (sin .zip no se le ofrece un instalador a la portable)
        #expect(UpdateChecker.candidate(from: Self.release([Self.asset("Terminal-NetDeck-1.3.0.msi")]), repo: Self.repo,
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
    }

    @Test func sustituyeLaCarpetaYConservaLosDatos() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent("NetDeckPortableTest-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }
        func escribir(_ texto: String, _ url: URL) throws {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(texto.utf8).write(to: url)
        }
        func leer(_ url: URL) -> String? { (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) } }

        // La app actual (vieja) con sus datos
        let app = base.appendingPathComponent("NetDeck portable")
        try escribir("viejo", app.appendingPathComponent("NetDeckWindows.exe"))
        try escribir("", app.appendingPathComponent("NetDeck.portable"))
        try escribir("viejo", app.appendingPathComponent("viejo.dll"))
        try escribir("mis sesiones", app.appendingPathComponent("datos/ssh_config"))

        // El .zip nuevo, como el de la release: una carpeta con el ejecutable y el marcador
        let fuente = base.appendingPathComponent("fuente")
        let raiz = fuente.appendingPathComponent("Terminal-NetDeck-1.3.0-portable-x64")
        try escribir("nuevo", raiz.appendingPathComponent("NetDeckWindows.exe"))
        try escribir("", raiz.appendingPathComponent("NetDeck.portable"))
        try escribir("nuevo", raiz.appendingPathComponent("Temas/tema.json"))
        let descarga = base.appendingPathComponent("descarga")
        try fm.createDirectory(at: descarga, withIntermediateDirectories: true)
        let zip = descarga.appendingPathComponent("Terminal-NetDeck-1.3.0-portable-x64.zip")
        try PortableUpdate.tar(["-a", "-cf", PortableUpdate.ruta(zip), "-C", PortableUpdate.ruta(fuente), "Terminal-NetDeck-1.3.0-portable-x64"])

        let nueva = try PortableUpdate.prepare(zip: zip)
        #expect(nueva.lastPathComponent == "Terminal-NetDeck-1.3.0-portable-x64")

        // Un proceso que ya ha terminado hace de «la app cerrada»
        let salir = Process()
        salir.executableURL = URL(fileURLWithPath: (ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows") + "\\System32\\cmd.exe")
        salir.arguments = ["/c", "exit"]
        try salir.run()
        salir.waitUntilExit()

        let script = descarga.appendingPathComponent("actualizar-portable.ps1")
        try Data(PortableUpdate.script.utf8).write(to: script)
        let ps = Process()
        ps.executableURL = URL(fileURLWithPath: (ProcessInfo.processInfo.environment["SystemRoot"] ?? "C:\\Windows")
                               + "\\System32\\WindowsPowerShell\\v1.0\\powershell.exe")
        ps.arguments = ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", PortableUpdate.ruta(script),
                        "-Proceso", String(salir.processIdentifier), "-Nueva", PortableUpdate.ruta(nueva),
                        "-App", PortableUpdate.ruta(app), "-SinAbrir"]
        try ps.run()
        ps.waitUntilExit()
        #expect(ps.terminationStatus == 0, "\(leer(descarga.appendingPathComponent("actualizar.log")) ?? "sin registro")")

        #expect(leer(app.appendingPathComponent("NetDeckWindows.exe")) == "nuevo")
        #expect(leer(app.appendingPathComponent("Temas/tema.json")) == "nuevo")
        #expect(!fm.fileExists(atPath: app.appendingPathComponent("viejo.dll").path))
        #expect(leer(app.appendingPathComponent("datos/ssh_config")) == "mis sesiones")
        #expect(fm.fileExists(atPath: app.appendingPathComponent("NetDeck.portable").path))
        #expect(!fm.fileExists(atPath: app.appendingPathComponent(".actualizacion-anterior").path))
    }
}
#endif
