import Foundation
import Testing
@testable import NetDeckCore

@Suite struct SessionGroupsTests {
    private static func file() -> SessionFile {
        var f = SessionFile()
        for (name, group) in [("core-01", "Core"), ("bastion", "Saltos"), ("pe-01", "Clientes/Madrid"), ("pe-02", "Clientes")] {
            var s = EditableSession.new(group: group, name: name, kind: .ssh)
            s.host = "192.0.2.1"
            f.sessions.append(s)
        }
        f.groupCredentials = ["Core": "AD", "Clientes/Madrid": "Madrid"]
        return f
    }

    private static func groups(_ f: SessionFile) -> [String: String] {
        Dictionary(uniqueKeysWithValues: f.sessions.map { ($0.name, $0.group) })
    }

    @Test func renombrarSeLlevaLasSesionesYLaContrasena() {
        var f = Self.file()
        f.renameGroup("Core", to: "Backbone")
        #expect(Self.groups(f)["core-01"] == "Backbone")
        #expect(f.groupCredentials["Backbone"] == "AD" && f.groupCredentials["Core"] == nil)
    }

    @Test func renombrarUnNombreVacioOIgualNoHaceNada() {
        var f = Self.file()
        f.renameGroup("Core", to: "  ")
        f.renameGroup("Core", to: "Core")
        #expect(Self.groups(f)["core-01"] == "Core")
        #expect(f.groupCredentials["Core"] == "AD")
    }

    @Test func conSubcarpetasCambiaLaRutaEntera() {
        var f = Self.file()
        f.renameGroup("Clientes", to: "Cuentas", includingSubfolders: true)
        #expect(Self.groups(f)["pe-01"] == "Cuentas/Madrid" && Self.groups(f)["pe-02"] == "Cuentas")
        #expect(f.groupCredentials["Cuentas/Madrid"] == "Madrid")
        var solo = Self.file()
        solo.renameGroup("Clientes", to: "Cuentas")
        #expect(Self.groups(solo)["pe-01"] == "Clientes/Madrid" && Self.groups(solo)["pe-02"] == "Cuentas")
    }

    @Test func quitarElGrupoDejaLasSesionesEnGeneral() {
        var f = Self.file()
        f.removeGroup("Core")
        #expect(f.sessions.count == 4 && Self.groups(f)["core-01"] == "General")
        #expect(f.groupCredentials["Core"] == nil)
        f.removeGroup("Clientes", includingSubfolders: true)
        #expect(Self.groups(f)["pe-01"] == "General" && f.groupCredentials["Clientes/Madrid"] == nil)
    }

    @Test func laContrasenaDelGrupoSePoneYSeQuita() {
        var f = Self.file()
        f.setGroupCredential("Otra", for: "Saltos")
        #expect(f.groupCredentials["Saltos"] == "Otra")
        f.setGroupCredential(nil, for: "Saltos")
        f.setGroupCredential("", for: "Core")
        #expect(f.groupCredentials["Saltos"] == nil && f.groupCredentials["Core"] == nil)
    }

    @Test func elNombreDeExportarSigueAlGrupo() {
        #expect(SessionExport.suggestedName(groups: nil, csv: false) == "sesiones.json")
        #expect(SessionExport.suggestedName(groups: ["Core"], csv: true) == "Core.csv")
        #expect(SessionExport.suggestedName(groups: ["Core", "Saltos"], csv: true) == "sesiones.csv")
    }

    @Test func seEscribeElArchivoExportado() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("export-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let list = SessionExport.select(Self.file().sessions, groups: ["Clientes"])
        #expect(list.count == 2)
        let csv = dir.appendingPathComponent("a.csv"), json = dir.appendingPathComponent("a.json")
        try SessionExport.write(list, csv: true, to: csv)
        try SessionExport.write(list, csv: false, to: json)
        #expect(try String(contentsOf: csv, encoding: .utf8).hasPrefix("grupo;nombre;"))
        #expect(try String(contentsOf: json, encoding: .utf8).contains("netdeck-sesiones"))
    }
}
