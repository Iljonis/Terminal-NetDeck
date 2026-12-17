import Foundation
import Testing
@testable import NetDeckCore

/// Las reglas de «Enviar a…» y del arrastre entre exploradores, y las de «Comparar con MD5 conocido» (las mismas en el
/// Mac y en Windows).
@Suite struct RemoteSendTests {
    private func entrada(_ ruta: String) -> RemoteEntry {
        RemoteEntry(name: RemotePath.name(ruta), path: ruta, kind: .file, size: 1)
    }

    @Test func sinRepetidosNoHayNadaQuePreguntar() {
        let envio = RemoteSend([entrada("/a/uno.cfg")], existing: ["dos.cfg"], caseInsensitive: false)
        #expect(envio.clashes.isEmpty)
        #expect(envio.plan(.replace)?["uno.cfg"] == "uno.cfg")
    }

    @Test func repetidosSegunElDestinoDistingaMayusculas() {
        let entradas = [entrada("/a/Uno.cfg")]
        #expect(RemoteSend(entradas, existing: ["uno.cfg"], caseInsensitive: false).clashes.isEmpty)
        #expect(RemoteSend(entradas, existing: ["uno.cfg"], caseInsensitive: true).clashes == ["Uno.cfg"])
    }

    @Test func saltandoTodoNoQuedaNadaQueCopiar() {
        let envio = RemoteSend([entrada("/a/uno.cfg")], existing: ["uno.cfg"], caseInsensitive: false)
        #expect(envio.plan(.skip) == nil)
        #expect(envio.plan(.keepBoth)?["uno.cfg"] == "uno 2.cfg")
    }

    @Test func mismaCarpetaDelMismoServidor() {
        let entradas = [entrada("/srv/backups/uno.cfg")]
        #expect(RemoteSend.ontoItself(entradas, into: "/srv/backups", sameServer: true))
        #expect(!RemoteSend.ontoItself(entradas, into: "/srv/backups", sameServer: false))
        #expect(!RemoteSend.ontoItself(entradas, into: "/srv/otra", sameServer: true))
    }

    @Test func loYaConocidoNoSeVuelveALeer() async throws {
        let hay = try await RemoteSend.existing(in: "/no/existe", of: LocalFileSystem(), known: ["a"])
        #expect(hay == ["a"])
    }

    @Test func compararConUnMD5Conocido() {
        let hash = "900150983cd24fb0d6963f7d28e17f72"
        #expect(TransferDigest.verdict("MD5 (abc) = \(hash.uppercased())", hash: hash) == true)
        #expect(TransferDigest.verdict("d41d8cd98f00b204e9800998ecf8427e  abc", hash: hash) == false)
        #expect(TransferDigest.verdict("esto no lleva un MD5", hash: hash) == nil)
        #expect(TransferDigest.verdict(hash, hash: nil) == nil)
    }

    @Test func fraccionLeida() {
        #expect(TransferDigest.fraction(read: 50, size: 200) == 0.25)
        #expect(TransferDigest.fraction(read: 300, size: 200) == 1)
        #expect(TransferDigest.fraction(read: 0, size: 0) == 1)
        #expect(TransferDigest.fraction(read: 10, size: nil) == nil)
    }
}
