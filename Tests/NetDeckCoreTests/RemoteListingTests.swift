import Foundation
import Testing
@testable import NetDeckCore

@Suite struct RemoteListingTests {
    private func e(_ name: String, _ kind: RemoteEntry.Kind = .file, size: Int64? = nil, mode: UInt32? = nil,
                   modified: Double? = nil) -> RemoteEntry {
        RemoteEntry(name: name, path: "/srv/" + name, kind: kind, size: size, permissions: mode,
                    modified: modified.map(Date.init(timeIntervalSince1970:)))
    }

    @Test func ocultosFueraSalvoSiSePiden() {
        let lista = [e(".bashrc"), e(".ssh", .directory), e("core-01.cfg")]
        #expect(RemoteListing().rows(lista).map(\.name) == ["core-01.cfg"])
        #expect(RemoteListing(showHidden: true).rows(lista).map(\.name) == [".ssh", ".bashrc", "core-01.cfg"])
    }

    @Test func filtroSinMayusculasYCarpetasSiempre() {
        let lista = [e("etc", .directory), e("Core-01.cfg"), e("bastion.log")]
        #expect(RemoteListing(filter: " core ").rows(lista).map(\.name) == ["etc", "Core-01.cfg"])
        #expect(RemoteListing(filter: "nada").rows(lista).map(\.name) == ["etc"])
    }

    @Test func ordenCarpetasPrimeroYPorColumna() {
        let lista = [e("b10.txt", size: 5, modified: 30), e("b2.txt", size: 50, modified: 10), e("z", .directory),
                     e("a", .directory)]
        #expect(RemoteListing().rows(lista).map(\.name) == ["a", "z", "b2.txt", "b10.txt"])
        var l = RemoteListing()
        l.sort(by: .size)
        #expect(l.sortKey == .size && l.ascending)
        #expect(l.rows(lista).suffix(2).map(\.name) == ["b10.txt", "b2.txt"])
        l.sort(by: .size)
        #expect(!l.ascending && l.rows(lista).first?.isDirectory == true)   // (al revés, pero las carpetas siguen arriba)
        #expect(l.rows(lista).suffix(2).map(\.name) == ["b2.txt", "b10.txt"])
        l.sort(by: .modified)
        #expect(l.ascending && l.rows(lista).suffix(2).map(\.name) == ["b2.txt", "b10.txt"])
    }

    @Test func bytesSoloDeArchivos() {
        var enlace = e("datos", .link, size: 900)
        enlace.linkToDirectory = true
        #expect(RemoteListing.bytes([e("a", size: 10), e("b"), e("c", .directory, size: 4096), enlace]) == 10)
    }

    @Test func iconoPorTipoYExtension() {
        var enlace = e("datos", .link)
        #expect(RemoteListing.icon(for: enlace) == .link)
        enlace.linkToDirectory = true
        #expect(RemoteListing.icon(for: enlace) == .folderLink)
        #expect(RemoteListing.icon(for: e("etc", .directory)) == .folder)
        #expect(RemoteListing.icon(for: e("fifo", .other)) == .other)
        #expect(RemoteListing.icon(for: e("core-01.CFG")) == .text)
        #expect(RemoteListing.icon(for: e("imagen.tar.gz")) == .archive)
        #expect(RemoteListing.icon(for: e("copia.sh")) == .code)
        #expect(RemoteListing.icon(for: e(".bashrc")) == .file)
        #expect(RemoteListing.icon(for: e("LEEME")) == .file)
        #expect(RemoteListing.fileExtension("raro.") == "")
    }
}

@Suite struct RemoteHistoryTests {
    @Test func atrasYAdelanteComoUnNavegador() {
        var h = RemoteHistory()
        h.visit(from: "", to: "/home/tu.usuario")                  // (la primera carpeta, al conectar, no cuenta)
        h.visit(from: "/home/tu.usuario", to: "/home/tu.usuario")  // (actualizar tampoco)
        #expect(h.back.isEmpty)
        h.visit(from: "/home/tu.usuario", to: "/etc")
        h.visit(from: "/etc", to: "/var/log")
        #expect(h.goBack(from: "/var/log") == "/etc")
        #expect(h.goBack(from: "/etc") == "/home/tu.usuario")
        #expect(h.goBack(from: "/home/tu.usuario") == nil && h.forward == ["/var/log", "/etc"])
        #expect(h.goForward(from: "/home/tu.usuario") == "/etc")
        h.visit(from: "/etc", to: "/tmp")                          // (ir a otra olvida lo de adelante)
        #expect(h.forward.isEmpty && h.back == ["/home/tu.usuario", "/etc"])
        #expect(h.goForward(from: "/tmp") == nil)
    }
}
