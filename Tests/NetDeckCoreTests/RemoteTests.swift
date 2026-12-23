import Foundation
import Testing
@testable import NetDeckCore

@Suite struct SFTPPacketTests {
    @Test func paqueteYLectura() throws {
        let p = SFTP.packet(.open, id: 7) {
            $0.string("/srv/archivo.txt")
            $0.u32(SFTP.OpenFlags.read.rawValue)
            $0.attributes(SFTP.Attributes(size: 10, permissions: 0o100644, mtime: 1_700_000_000))
        }
        var buf = p + Data([0, 0])                         // (lo que sobra es del siguiente paquete)
        let out = try SFTP.split(&buf)
        #expect(out.count == 1 && out[0].kind == SFTP.Kind.open.rawValue && buf == Data([0, 0]))
        var r = SFTP.Reader(out[0].body)
        #expect(try r.u32() == 7)
        #expect(try r.string() == "/srv/archivo.txt")
        #expect(try r.u32() == 1)
        let a = try r.attributes()
        #expect(a.size == 10 && a.permissions == 0o100644 && a.mtime == 1_700_000_000 && a.kind == .file)
    }

    @Test func paqueteIncompletoEspera() throws {
        let p = SFTP.packet(.realpath, id: 1) { $0.string(".") }
        var buf = Data(p.prefix(6))
        #expect(try SFTP.split(&buf).isEmpty && buf.count == 6)
        buf.append(p.dropFirst(6))
        #expect(try SFTP.split(&buf).count == 1 && buf.isEmpty)
    }

    @Test func longitudAbsurdaEsError() {
        var buf = Data([0x7F, 0xFF, 0xFF, 0xFF, 1])
        #expect(throws: RemoteError.self) { try SFTP.split(&buf) }
    }

    @Test func dueñoDelLongname() {
        let o = SFTP.owner(fromLongname: "-rw-r--r--    1 tu.usuario staff      1234 Jan  1 12:00 a.txt")
        #expect(o?.owner == "tu.usuario" && o?.group == "staff")
        #expect(SFTP.owner(fromLongname: "a.txt") == nil)
    }
}

@Suite struct RemotePathTests {
    @Test func rutas() {
        #expect(RemotePath.join("/", "etc") == "/etc")
        #expect(RemotePath.join("/var", "log") == "/var/log")
        #expect(RemotePath.parent("/var/log") == "/var")
        #expect(RemotePath.parent("/var") == "/")
        #expect(RemotePath.parent("/") == "/")
        #expect(RemotePath.parent("/var/log/") == "/var")
        #expect(RemotePath.name("/var/log") == "log")
        #expect(RemotePath.breadcrumbs("/var/log").map(\.path) == ["/", "/var", "/var/log"])
    }

    @Test func nombresVálidos() {
        #expect(RemotePath.isValidName("informe 2024.txt"))
        #expect(!RemotePath.isValidName(""))
        #expect(!RemotePath.isValidName(".."))
        #expect(!RemotePath.isValidName("a/b"))
        #expect(!RemotePath.isValidName("a\r\nDELE b"))       // (en FTP sería otra orden)
    }

    @Test func permisosYOrden() {
        let d = RemoteEntry(name: "b", path: "/b", kind: .directory, permissions: 0o755)
        let f = RemoteEntry(name: "a", path: "/a", kind: .file, permissions: 0o640)
        #expect(d.permissionString == "drwxr-xr-x" && f.permissionString == "-rw-r-----")
        #expect(RemoteEntry.sorted([f, d]).map(\.name) == ["b", "a"])
        #expect(RemoteEntry(name: "x", path: "/x", kind: .file).permissionString == "—")
    }
}

@Suite struct FTPParseTests {
    /// Respuestas de varias líneas (Pure-FTPd empieza el saludo con «220---------- Welcome…»).
    #if os(Windows)
    @Test func mlsdConFinalesCRLF() {
        let bytes = Data("type=dir; carpeta\r\ntype=file; ejemplo.txt\r\n".utf8)
        let entries = FTPParse.windowsListingLines(bytes).compactMap { FTPParse.mlsd($0, in: "/") }
        #expect(entries.map(\.name) == ["carpeta", "ejemplo.txt"])
    }
    #endif

    @Test func respuestasDeVariasLineas() throws {
        let start = try FTPParse.replyStart("220---------- Welcome to Pure-FTPd ----------")
        #expect(start.code == 220 && start.more && start.text == "--------- Welcome to Pure-FTPd ----------")
        var lines = [start.text]
        #expect(!FTPParse.replyEnds("220-You are user number 1 of 50 allowed.", code: 220, into: &lines))
        #expect(!FTPParse.replyEnds(" UTF8", code: 220, into: &lines))                 // (sin código: RFC 959)
        #expect(FTPParse.replyEnds("220 You will be disconnected after 15 minutes.", code: 220, into: &lines))
        #expect(lines == ["--------- Welcome to Pure-FTPd ----------", "You are user number 1 of 50 allowed.", " UTF8",
                          "You will be disconnected after 15 minutes."])
        let one = try FTPParse.replyStart("500 Unknown command")
        #expect(one.code == 500 && !one.more)
        #expect(throws: RemoteError.self) { try FTPParse.replyStart("hola") }
    }

    @Test func pasivo() {
        #expect(FTPParse.epsvPort("Entering Extended Passive Mode (|||6446|)") == 6446)
        #expect(FTPParse.pasvPort("Entering Passive Mode (192,0,2,7,19,77).") == UInt16(19 * 256 + 77))
        #expect(FTPParse.pasvPort("Entering Passive Mode") == nil)
        #expect(FTPParse.quotedPath("\"/home/tu.usuario\" is the current directory") == "/home/tu.usuario")
        #expect(FTPParse.quotedPath("\"/a\"\"b\" ok") == "/a\"b")
    }

    @Test func mlsd() {
        let e = FTPParse.mlsd("type=dir;modify=20240101120000;UNIX.mode=0755; copias de seguridad", in: "/srv")
        #expect(e?.name == "copias de seguridad" && e?.kind == .directory && e?.permissions == 0o755 && e?.path == "/srv/copias de seguridad")
        let f = FTPParse.mlsd("type=file;size=1234;modify=20240101120000; a.txt", in: "/")
        #expect(f?.size == 1234 && f?.kind == .file && f?.modified != nil)
        #expect(FTPParse.mlsd("type=cdir; .", in: "/") == nil)
    }

    @Test func listUnixYWindows() {
        let now = Date(timeIntervalSince1970: 1_717_200_000)                 // (junio de 2024)
        let d = FTPParse.list("drwxr-xr-x    2 tu.usuario staff     4096 Jan  1 12:00 mis copias", in: "/srv", now: now)
        #expect(d?.name == "mis copias" && d?.kind == .directory && d?.permissions == 0o755 && d?.owner == "tu.usuario")
        let f = FTPParse.list("-rw-r--r--    1 0 0  1234 Mar 3  2021 a.txt", in: "/", now: now)
        #expect(f?.size == 1234 && f?.kind == .file && f?.modified != nil)
        let l = FTPParse.list("lrwxrwxrwx    1 0 0  4 Mar 3  2021 www -> html", in: "/", now: now)
        #expect(l?.name == "www" && l?.kind == .link)
        let w = FTPParse.list("01-31-24  09:15AM       <DIR>          Informes", in: "/", now: now)
        #expect(w?.name == "Informes" && w?.kind == .directory)
        let wf = FTPParse.list("01-31-24  09:15AM              2048 datos.csv", in: "/", now: now)
        #expect(wf?.size == 2048 && wf?.kind == .file)
        #expect(FTPParse.list("total 12", in: "/", now: now) == nil)
        // (un servidor hostil no saca rutas fuera de la carpeta)
        #expect(FTPParse.mlsd("type=file;size=1; ../../etc/x", in: "/srv") == nil)
        #expect(FTPParse.list("-rw-r--r-- 1 0 0 1 Mar 3 2021 a/b", in: "/", now: now) == nil)
        #expect(RemoteOps.isSafeRelative("conf/sub/x.txt") && !RemoteOps.isSafeRelative("conf/../../x")
                && !RemoteOps.isSafeRelative("/x"))
    }
}

/// Lector y escritor en memoria (para probar el puente sin red).
final class MemoryReader: RemoteReader, @unchecked Sendable {
    private var chunks: [Data]
    private let failAt: Int?
    private var n = 0
    init(_ chunks: [Data], failAt: Int? = nil) { self.chunks = chunks; self.failAt = failAt }
    func read() async throws -> Data? {
        defer { n += 1 }
        if let failAt, n == failAt { throw RemoteError("se cae") }
        return chunks.isEmpty ? nil : chunks.removeFirst()
    }
    func close() async {}
}

final class MemoryWriter: RemoteWriter, @unchecked Sendable {
    var data = Data()
    var finished = false, aborted = false
    func write(_ d: Data) async throws {
        try await Task.sleep(for: .microseconds(50))       // (más lento que el origen: la cola se llena)
        data.append(d)
    }
    func finish() async throws { finished = true }
    func abort() async { aborted = true }
}

@Suite struct TransferTests {
    /// «Comparar con MD5 conocido»: vale el MD5 solo o la línea entera de cada herramienta; un SHA-256 no cuenta.
    @Test func md5PegadoDeCualquierHerramienta() {
        let h = "9e107d9d372bb6826bd81d3542a419d6"
        #expect(TransferDigest.extract(h) == h)
        #expect(TransferDigest.extract("  \(h.uppercased())\n") == h)
        #expect(TransferDigest.extract("\(h)  firmware.bin") == h)                                // md5sum
        #expect(TransferDigest.extract("MD5 (firmware.bin) = \(h)") == h)                        // md5 de macOS
        #expect(TransferDigest.extract("verify /md5 (flash:c9300-17.9.bin) = \(h)") == h)        // Cisco
        #expect(TransferDigest.extract(String(h.dropLast())) == nil)
        #expect(TransferDigest.extract(String(repeating: "ab", count: 32)) == nil)                // (SHA-256)
        #expect(TransferDigest.extract("") == nil)
    }

    @Test func md5ConProgreso() async throws {
        let body = Data((0..<200_000).map { UInt8(truncatingIfNeeded: $0 &* 3) })
        let seen = Counter()
        let hash = try await TransferDigest.of(BlobReader(body)) { seen.set($0) }
        #expect(hash == TransferDigest.hexOf(body))
        #expect(seen.value == Int64(body.count))
    }

    /// El progreso del MD5 va a saltos (no un aviso por trozo, que inundaría la ventana) y siempre llega al final.
    @Test func md5ProgresoASaltos() async throws {
        let body = Data(repeating: 9, count: 5 * Int(TransferDigest.progressStep) + 1234)
        let calls = Counter(), last = Counter()
        let hash = try await TransferDigest.of(BlobReader(body)) { n in calls.add(); last.set(n) }
        #expect(hash == TransferDigest.hexOf(body))
        #expect(last.value == Int64(body.count))
        #expect(calls.count <= 6)
        let empty = Counter()
        _ = try await TransferDigest.of(BlobReader(Data())) { empty.set($0); empty.add() }
        #expect(empty.count == 1 && empty.value == 0)
    }

    /// Cerrar la ventana del MD5 cancela la lectura: para enseguida y cierra el archivo (nada sigue leyendo).
    @Test func md5CanceladoCierraElLector() async throws {
        let r = EndlessReader()
        let task = Task { try await TransferDigest.of(r) }
        while r.reads < 3 { try await Task.sleep(for: .milliseconds(2)) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(r.closed)
        let after = r.reads
        try await Task.sleep(for: .milliseconds(30))
        #expect(r.reads == after)
    }

    @Test func copiaEnOrdenYConProgreso() async throws {
        let chunks = (0..<200).map { i in Data(repeating: UInt8(i % 256), count: 1000 + i) }
        let w = MemoryWriter()
        let seen = Counter()
        let n = try await Transfer.copy(from: MemoryReader(chunks), to: w, capacity: 4) { seen.set($0) }
        #expect(w.data == chunks.reduce(Data(), +) && w.finished && !w.aborted)
        #expect(n == Int64(w.data.count) && seen.value == n)
    }

    @Test func errorDelOrigenAbortaElDestino() async {
        let w = MemoryWriter()
        await #expect(throws: RemoteError.self) {
            try await Transfer.copy(from: MemoryReader([Data([1]), Data([2]), Data([3])], failAt: 2), to: w)
        }
        #expect(w.aborted && !w.finished)
    }

    /// Además del número de trozos, un tope de bytes (la RAM del puente no depende del tamaño del trozo).
    @Test func colaConTopeDeBytes() async throws {
        let pipe = ChunkPipe(capacity: 100, maxBytes: 10)
        try await pipe.put(Data(count: 8))
        let second = Task { try await pipe.put(Data(count: 8)) }       // (8 + 8 > 10: espera)
        try await Task.sleep(for: .milliseconds(20))
        #expect(try await pipe.take()?.count == 8)
        try await second.value
        try await pipe.put(Data(count: 1))                             // (8 + 1 cabe)
        await pipe.finish()
        #expect(try await pipe.take()?.count == 8)
        #expect(try await pipe.take()?.count == 1)
        #expect(try await pipe.take() == nil)
    }

    /// Si lo que se relee del destino no es lo enviado, no se deja con el nombre bueno (y el temporal se borra).
    @Test func md5DistintoNoSeGuarda() async throws {
        let fs = MemoryFileSystem(corruptReads: true)
        fs.files["/d/a.bin"] = Data("antes".utf8)
        let w = try await AtomicRemoteWriter.open(fs, "/d/a.bin", verify: true)
        await #expect(throws: IntegrityError.self) { try await Transfer.copy(from: BlobReader(Data("nuevo".utf8)), to: w) }
        #expect(fs.files == ["/d/a.bin": Data("antes".utf8)])
        // (sin comprobar, se guarda: el MD5 sólo se mira si se pide)
        let w2 = try await AtomicRemoteWriter.open(fs, "/d/a.bin", verify: false)
        try await Transfer.copy(from: BlobReader(Data("nuevo".utf8)), to: w2)
        #expect(fs.files == ["/d/a.bin": Data("nuevo".utf8)])
    }

    /// Borrar en un servidor que no contesta: se corta con `RemoteTimeout` (no se queda esperando para siempre) y
    /// la tarea acaba enseguida; uno que contesta, borra.
    @Test func borrarEnUnServidorMudoSeCorta() async throws {
        let mudo = MemoryFileSystem(hangs: true)
        mudo.files["/d/a.txt"] = Data("x".utf8)
        let entry = RemoteEntry(name: "a.txt", path: "/d/a.txt", kind: .file)
        let t0 = ContinuousClock.now
        await #expect(throws: RemoteTimeout(seconds: 1)) { try await RemoteOps.removeRecursively(mudo, entry, timeout: 1) }
        #expect(ContinuousClock.now - t0 < .seconds(15))
        #expect(mudo.files["/d/a.txt"] != nil)
        let bueno = MemoryFileSystem()
        bueno.files["/d/a.txt"] = Data("x".utf8)
        try await RemoteOps.removeRecursively(bueno, entry, timeout: 1)
        #expect(bueno.files.isEmpty)
    }

    /// Una carpeta del servidor con ese nombre y un archivo dentro.
    private func servidor(conCarpeta nombre: String) -> (fs: MemoryFileSystem, carpeta: RemoteEntry) {
        let ruta = "/srv/" + nombre
        let fs = MemoryFileSystem(listing: [ruta: [RemoteEntry(name: "a.txt", path: ruta + "/a.txt", kind: .file, size: 1)]])
        fs.files = [ruta + "/a.txt": Data("x".utf8)]
        return (fs, RemoteEntry(name: nombre, path: ruta, kind: .directory))
    }

    /// Los nombres de lo que se copia los pone el servidor: en Windows, «..\x», «C:» o «dir.» serían otra carpeta. La copia
    /// se para sin escribir nada; donde el nombre vale (el Mac, otro servidor), se copia como siempre.
    @Test func losNombresDelServidorNoCambianDeCarpeta() async throws {
        for nombre in ["..\\..\\fuera", "C:", "dir.", "a:b"] {
            let (src, carpeta) = servidor(conCarpeta: nombre)
            let windows = MemoryFileSystem(windowsNames: true), otro = MemoryFileSystem()
            await #expect(throws: RemoteError.self, "\(nombre)") {
                try await TransferRun.bridge([carpeta], from: src, to: windows, dir: "/C:/Datos", verify: false, report: TransferReport())
            }
            #expect(windows.files.isEmpty, "\(nombre)")
            try await TransferRun.bridge([carpeta], from: src, to: otro, dir: "/copia", verify: false, report: TransferReport())
            #expect(otro.files == ["/copia/\(nombre)/a.txt": Data("x".utf8)])
        }
    }

    /// Lo mismo con el disco de verdad: la carpeta de fuera ya existe (es lo que haría falta para escribir en ella).
    @Test func elPanelLocalNoEscribeFueraDeLaCarpetaElegida() async throws {
        let raiz = FileManager.default.temporaryDirectory.appendingPathComponent("netdeck-fuera-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: raiz) }
        let destino = raiz.appendingPathComponent("a/b"), fuera = raiz.appendingPathComponent("fuera")
        for d in [destino, fuera] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        let (src, carpeta) = servidor(conCarpeta: "..\\..\\fuera")
        let dir = LocalFileSystem.virtual(destino.path, windows: LocalFileSystem.isWindows)
        try? await TransferRun.bridge([carpeta], from: src, to: LocalFileSystem(usesTrash: false), dir: dir, verify: false,
                                      report: TransferReport())
        #expect(try FileManager.default.contentsOfDirectory(atPath: fuera.path).isEmpty)
        // («/» es «Este equipo» en Windows, no una carpeta: nada de rutas relativas a la de la app; en el Mac no se puede)
        await #expect(throws: RemoteError.self) {
            try await LocalFileSystem(usesTrash: false).makeDirectory("/netdeck-\(UUID().uuidString)")
        }
    }

    /// Editar: la copia de este equipo lleva el nombre del servidor, que en Windows no puede llevar a otra carpeta.
    @Test func editarNoSaleDeSuCarpeta() async throws {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("netdeck-edit-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        let fs = MemoryFileSystem(), ruta = "/srv/..\\..\\x.cfg"
        fs.files = [ruta: Data("hostname core-01\n".utf8)]
        if LocalFileSystem.isWindows {
            await #expect(throws: RemoteError.self) { _ = try await RemoteEdit.download(fs, ruta, into: work) }
            #expect(!FileManager.default.fileExists(atPath: work.path))
        } else {
            let f = try await RemoteEdit.download(fs, ruta, into: work)
            #expect(f.local.lastPathComponent == "..\\..\\x.cfg" && f.local.path.hasPrefix(work.path + "/"))
        }
    }

    @Test func colaConTope() async throws {
        let pipe = ChunkPipe(capacity: 2)
        try await pipe.put(Data([1]))
        try await pipe.put(Data([2]))
        let third = Task { try await pipe.put(Data([3])) }      // (espera: la cola está llena)
        try await Task.sleep(for: .milliseconds(20))
        #expect(try await pipe.take() == Data([1]))
        try await third.value
        await pipe.finish()
        #expect(try await pipe.take() == Data([2]))
        #expect(try await pipe.take() == Data([3]))
        #expect(try await pipe.take() == nil)
    }
}

/// Lee de memoria a trozos de 64 KiB.
final class BlobReader: RemoteReader, @unchecked Sendable {
    private let lock = NSLock()
    private var rest: Data
    init(_ d: Data) { rest = d }
    func read() async throws -> Data? {
        lock.withLock {
            guard !rest.isEmpty else { return nil }
            let d = Data(rest.prefix(65_536))
            rest = Data(rest.dropFirst(d.count))
            return d
        }
    }
    func close() async {}
}

/// Un servidor en memoria (para el escritor atómico); `corruptReads`: lo que se lee viene cambiado.
final class MemoryFileSystem: RemoteFileSystem, @unchecked Sendable {
    let label = "memoria"
    private let lock = NSLock()
    private var store: [String: Data] = [:]
    let corruptReads: Bool
    /// Un servidor que no contesta: borrar se queda esperando (hasta que se cancela).
    let hangs: Bool
    /// Sólo admite los nombres que valen en Windows (como el panel local de allí).
    let windowsNames: Bool
    /// Lo que enseña `list` de cada carpeta (sin entrada, nada).
    let listing: [String: [RemoteEntry]]
    init(corruptReads: Bool = false, hangs: Bool = false, windowsNames: Bool = false, listing: [String: [RemoteEntry]] = [:]) {
        self.corruptReads = corruptReads
        self.hangs = hangs
        self.windowsNames = windowsNames
        self.listing = listing
    }
    func isValidName(_ name: String) -> Bool { LocalFileSystem.isValidName(name, windows: windowsNames) }
    var files: [String: Data] {
        get { lock.withLock { store } }
        set { lock.withLock { store = newValue } }
    }

    final class Writer: RemoteWriter, @unchecked Sendable {
        let fs: MemoryFileSystem, path: String
        private var data = Data()
        init(fs: MemoryFileSystem, path: String) { self.fs = fs; self.path = path }
        func write(_ d: Data) async throws { data += d }
        func finish() async throws { fs.files[path] = data }
        func abort() async {}
    }

    func home() async throws -> String { "/" }
    func list(_ path: String) async throws -> [RemoteEntry] { listing[path] ?? [] }
    func makeDirectory(_ path: String) async throws {}
    func remove(_ path: String, directory: Bool) async throws {
        if hangs { try await Task.sleep(for: .seconds(3600)) }
        files[path] = nil
    }
    /// Como RNTO de FTP: sustituye lo que haya (y `list` no enseña nada, como un LIST sin ocultos).
    func rename(_ from: String, to: String) async throws {
        guard let d = files[from] else { throw RemoteError("no existe") }
        files[from] = nil
        files[to] = d
    }
    func size(of path: String) async -> Int64? { files[path].map { Int64($0.count) } }
    func lookup(_ path: String) async throws -> RemoteEntry.Kind? { files[path] != nil ? .file : nil }
    func openRead(_ path: String) async throws -> any RemoteReader {
        guard var d = files[path] else { throw RemoteError("no existe") }
        if corruptReads, !d.isEmpty { d[0] ^= 0xFF }
        return BlobReader(d)
    }
    func openWrite(_ path: String) async throws -> any RemoteWriter { Writer(fs: self, path: path) }
    func close() async {}
}

final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var v: Int64 = 0
    private var n = 0
    func set(_ n: Int64) { lock.withLock { v = n } }
    func add() { lock.withLock { n += 1 } }
    var value: Int64 { lock.withLock { v } }
    var count: Int { lock.withLock { n } }
}

/// Un archivo que no se acaba nunca (lento): sólo para con la cancelación.
final class EndlessReader: RemoteReader, @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0, isClosed = false
    var reads: Int { lock.withLock { n } }
    var closed: Bool { lock.withLock { isClosed } }
    func read() async throws -> Data? {
        try await Task.sleep(for: .milliseconds(1))
        lock.withLock { n += 1 }
        return Data(repeating: 1, count: 32_768)
    }
    func close() async { lock.withLock { isClosed = true } }
}

@Suite struct MoveTests {
    @Test func carpetaDeDestino() {
        #expect(RemoteOps.cleanDirectory("/srv/imagenes/") == "/srv/imagenes")
        #expect(RemoteOps.cleanDirectory("//srv//x") == "/srv/x")
        #expect(RemoteOps.cleanDirectory("/") == "/")
        #expect(RemoteOps.cleanDirectory("srv/x") == nil)                  // (relativa)
        #expect(RemoteOps.cleanDirectory("/srv/../etc") == nil)
        #expect(RemoteOps.cleanDirectory("/srv/./x") == nil)
        #expect(RemoteOps.cleanDirectory("/srv/x\r\nDELE y") == nil)        // (FTP: otra orden)
    }

    /// Un servidor cuyo listado no enseña lo que hay y cuyo rename sustituye (FTP): no se pisa nada.
    @Test func moverNoPisaAunqueElListadoNoLoEnseñe() async throws {
        let fs = MemoryFileSystem()
        fs.files = ["/a/.oculto": Data("nuevo".utf8), "/b/.oculto": Data("ya estaba".utf8)]
        let e = RemoteEntry(name: ".oculto", path: "/a/.oculto", kind: .file)
        await #expect(throws: RemoteError.self) { try await RemoteOps.move(fs, [e], to: "/b") }
        #expect(fs.files["/b/.oculto"] == Data("ya estaba".utf8) && fs.files["/a/.oculto"] != nil)
    }

    /// Renombrar tampoco pisa: lo que hay con ese nombre se queda como estaba.
    @Test func renombrarNoPisa() async throws {
        let fs = MemoryFileSystem()
        fs.files = ["/a/uno": Data("1".utf8), "/a/dos": Data("2".utf8), "/a/TRES": Data("3".utf8), "/a/tres": Data("tres".utf8)]
        let uno = RemoteEntry(name: "uno", path: "/a/uno", kind: .file), tres = RemoteEntry(name: "tres", path: "/a/tres", kind: .file)
        await #expect(throws: RemoteError.self) { try await RemoteOps.rename(fs, uno, to: "dos") }
        await #expect(throws: RemoteError.self) { try await RemoteOps.rename(fs, uno, to: "../dos") }
        #expect(fs.files["/a/uno"] == Data("1".utf8) && fs.files["/a/dos"] == Data("2".utf8))
        // (sólo mayúsculas: manda la lista)
        let otro = MemoryFileSystem(listing: ["/a": [tres, RemoteEntry(name: "TRES", path: "/a/TRES", kind: .file)]])
        otro.files = fs.files
        await #expect(throws: RemoteError.self) { try await RemoteOps.rename(otro, tres, to: "TRES") }
        #expect(otro.files["/a/TRES"] == Data("3".utf8))
        let solo = MemoryFileSystem(listing: ["/a": [tres]])
        solo.files = ["/a/tres": Data("tres".utf8)]
        try await RemoteOps.rename(solo, tres, to: "TRES")
        #expect(solo.files["/a/TRES"] == Data("tres".utf8) && solo.files["/a/tres"] == nil)
        try await RemoteOps.rename(fs, uno, to: "nuevo")
        #expect(fs.files["/a/nuevo"] == Data("1".utf8) && fs.files["/a/uno"] == nil)
        #if !os(Windows)                                        // (las dos ayudas son de tests que allí no se compilan)
        // (un servidor que no aclara si hay algo: sólo si su rename no pisa, que decida él)
        let raro = SFTPLikeFileSystem()
        raro.files = ["/a/uno": Data("1".utf8)]
        raro.lookupError = RemoteError("respuesta rara")
        await #expect(throws: RemoteError.self) { try await RemoteOps.rename(raro, uno, to: "nuevo") }
        try await RemoteOps.rename(EdicionFallosFS(raro, path: "/", failure: .reject, noReplace: true), uno, to: "nuevo")
        #expect(raro.files["/a/nuevo"] == Data("1".utf8) && raro.files["/a/uno"] == nil)
        #endif
    }

    @Test func queNoSePuedeMover() {
        let dir = RemoteEntry(name: "conf", path: "/srv/conf", kind: .directory)
        let file = RemoteEntry(name: "a.cfg", path: "/srv/a.cfg", kind: .file)
        #expect(RemoteOps.moveProblem(file, to: "/srv") == .sameFolder)
        #expect(RemoteOps.moveProblem(file, to: "/srv/conf") == nil)
        #expect(RemoteOps.moveProblem(dir, to: "/srv/conf") == .intoItself)
        #expect(RemoteOps.moveProblem(dir, to: "/srv/conf/sub") == .intoItself)
        #expect(RemoteOps.moveProblem(dir, to: "/srv/conf-viejo") == nil)    // (empieza igual, pero es otra)
        #expect(RemoteOps.moveProblem(dir, to: "/") == nil)
    }
}

/// Contra el sftp-server de verdad del Mac (/usr/libexec/sftp-server, sin ssh ni red), en una carpeta temporal.
@Suite(.serialized) struct SFTPServerTests {
    static let server = "/usr/libexec/sftp-server"

    func connect() async throws -> SFTPFileSystem {
        try await SFTPFileSystem.connect(label: "prueba", executable: Self.server, arguments: [], environment: [:])
    }

    func tempDir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("netdeck-sftp-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d.resolvingSymlinksInPath()
    }

    /// Sustituir un archivo: se escribe en «.nombre.xxxx.part», se comprueba el MD5 releyéndolo y se renombra encima.
    /// Cancelada a medias, el que había queda intacto y no queda ningún temporal.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: server)))
    func sustituirSinMedioArchivoYConMD5() async throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fs = try await connect()
        defer { Task { await fs.close() } }
        let path = dir.path + "/config.bak"
        try Data("versión buena".utf8).write(to: URL(fileURLWithPath: path))
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)

        // (una copia que se cancela a medias: el original sigue igual)
        let big = Data(repeating: 7, count: 3_000_000)
        let w1 = try await AtomicRemoteWriter.open(fs, path, verify: true)
        try await w1.write(big.prefix(1_000_000))
        await w1.abort()
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "versión buena")
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["config.bak"])

        // (la buena: sustituye, con MD5 comprobado)
        let w2 = try await AtomicRemoteWriter.open(fs, path, verify: true)
        try await Transfer.copy(from: BlobReader(big), to: w2)
        #expect(try Data(contentsOf: URL(fileURLWithPath: path)) == big)
        #expect(await w2.digest == "\(TransferDigest.hexOf(big))")
        // (sin «.old» ni «.part» de más, y con los permisos del que había)
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["config.bak"])
        #expect(try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? Int == 0o600)

        // (si con ese nombre hay una carpeta, no se aparta ni se esconde: error antes de escribir y todo como estaba)
        try FileManager.default.createDirectory(atPath: dir.path + "/sub", withIntermediateDirectories: false)
        try Data("dentro".utf8).write(to: URL(fileURLWithPath: dir.path + "/sub/a.txt"))
        await #expect(throws: (any Error).self) { _ = try await AtomicRemoteWriter.open(fs, dir.path + "/sub", verify: true) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() == ["config.bak", "sub"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path + "/sub") == ["a.txt"])
    }

    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: server)))
    func listarEscribirLeerRenombrarBorrar() async throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fs = try await connect()
        defer { Task { await fs.close() } }
        #expect(try await fs.home().hasPrefix("/"))

        try await fs.makeDirectory(dir.path + "/sub")
        let body = Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })        // (varios trozos de 32 KiB)
        let w = try await fs.openWrite(dir.path + "/datos.bin")
        try await w.write(body)
        try await w.finish()
        #expect(try Data(contentsOf: dir.appendingPathComponent("datos.bin")) == body)
        #expect(await fs.size(of: dir.path + "/datos.bin") == Int64(body.count))

        let list = try await fs.list(dir.path)
        #expect(list.map(\.name) == ["sub", "datos.bin"])
        #expect(list[0].isDirectory && list[1].size == Int64(body.count) && list[1].permissions != nil)

        let r = try await fs.openRead(dir.path + "/datos.bin")
        var back = Data()
        while let d = try await r.read() { back.append(d) }
        await r.close()
        #expect(back == body)

        try await fs.rename(dir.path + "/datos.bin", to: dir.path + "/sub/movido.bin")
        #expect(try await fs.list(dir.path + "/sub").map(\.name) == ["movido.bin"])
        try await RemoteOps.removeRecursively(fs, RemoteEntry(name: "sub", path: dir.path + "/sub", kind: .directory))
        #expect(try await fs.list(dir.path).isEmpty)
        await #expect(throws: RemoteError.self) { try await fs.list(dir.path + "/no-existe") }
    }

    /// Mover en el mismo servidor: `rename` (mismo contenido, sin copias ni temporales); si algo no se puede (ya existe
    /// en el destino, una carpeta dentro de sí misma, destino no válido) no se mueve nada.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: server)))
    func moverSinPisarNiCopiar() async throws {
        let dir = try tempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let fs = try await connect()
        defer { Task { await fs.close() } }
        let root = dir.path
        let body = Data((0..<100_000).map { UInt8(truncatingIfNeeded: $0 &* 13) })
        try FileManager.default.createDirectory(atPath: root + "/conf/sub", withIntermediateDirectories: true)
        try FileManager.default.createDirectory(atPath: root + "/destino", withIntermediateDirectories: true)
        try body.write(to: URL(fileURLWithPath: root + "/imagen.bin"))
        try Data("x".utf8).write(to: URL(fileURLWithPath: root + "/conf/sub/x.txt"))
        try Data("ya estaba".utf8).write(to: URL(fileURLWithPath: root + "/destino/imagen.bin"))
        let image = RemoteEntry(name: "imagen.bin", path: root + "/imagen.bin", kind: .file)
        let conf = RemoteEntry(name: "conf", path: root + "/conf", kind: .directory)

        // (en el destino ya hay uno con ese nombre: ni ése ni la carpeta se mueven, y el de allí sigue igual)
        await #expect(throws: RemoteError.self) { try await RemoteOps.move(fs, [conf, image], to: root + "/destino") }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root).sorted() == ["conf", "destino", "imagen.bin"])
        #expect(try String(contentsOfFile: root + "/destino/imagen.bin", encoding: .utf8) == "ya estaba")

        // (una carpeta dentro de sí misma, o un destino con «..»: nada)
        await #expect(throws: RemoteError.self) { try await RemoteOps.move(fs, [image, conf], to: root + "/conf/sub") }
        await #expect(throws: RemoteError.self) { try await RemoteOps.move(fs, [image], to: root + "/conf/../destino") }
        #expect(FileManager.default.fileExists(atPath: root + "/imagen.bin"))

        // (la buena: archivo y carpeta con lo de dentro, mismo contenido; lo que ya estaba allí se salta)
        try FileManager.default.removeItem(atPath: root + "/destino/imagen.bin")
        let moved = try await RemoteOps.move(fs, [image, conf], to: root + "/destino/")
        #expect(moved == [root + "/destino/imagen.bin", root + "/destino/conf"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: root) == ["destino"])
        #expect(try Data(contentsOf: URL(fileURLWithPath: root + "/destino/imagen.bin")) == body)
        #expect(FileManager.default.fileExists(atPath: root + "/destino/conf/sub/x.txt"))
        let again = RemoteEntry(name: "imagen.bin", path: root + "/destino/imagen.bin", kind: .file)
        #expect(try await RemoteOps.move(fs, [again], to: root + "/destino").isEmpty)
    }

    /// El puente: de un servidor a otro (dos conexiones), en memoria.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: server)))
    func puenteEntreServidores() async throws {
        let a = try tempDir(), b = try tempDir()
        defer { try? FileManager.default.removeItem(at: a); try? FileManager.default.removeItem(at: b) }
        let body = Data((0..<1_500_000).map { UInt8(truncatingIfNeeded: $0 &* 7 &+ 3) })
        try body.write(to: a.appendingPathComponent("imagen.bin"))
        let src = try await connect(), dst = try await connect()
        defer { Task { await src.close(); await dst.close() } }
        let n = try await Transfer.copy(from: try await src.openRead(a.path + "/imagen.bin"),
                                        to: try await dst.openWrite(b.path + "/imagen.bin"))
        #expect(n == Int64(body.count))
        #expect(try Data(contentsOf: b.appendingPathComponent("imagen.bin")) == body)

        // carpeta entera
        try FileManager.default.createDirectory(at: a.appendingPathComponent("conf/sub"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: a.appendingPathComponent("conf/sub/x.txt"))
        let plan = try await RemoteOps.plan(src, RemoteEntry(name: "conf", path: a.path + "/conf", kind: .directory))
        #expect(plan.map(\.relative) == ["conf", "conf/sub", "conf/sub/x.txt"])
    }

    /// Ruta, tamaño y MD5 de un archivo del Mac (para ver que el origen sigue igual).
    func fingerprint(_ path: String) throws -> (Int64, String) {
        let d = try Data(contentsOf: URL(fileURLWithPath: path))
        return (Int64(d.count), TransferDigest.hexOf(d))
    }

    /// Copiar es sólo leer del origen: tras el puente (sustituyendo uno que ya estaba en el destino, que es cuando se
    /// aparta y se borra algo) y tras bajarlo al Mac, el original sigue en su ruta con el mismo tamaño y MD5, y ni el
    /// origen ni el destino han recibido un borrar, renombrar o escribir sobre su ruta.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: server)))
    func copiarNoTocaElOrigen() async throws {
        let a = try tempDir(), b = try tempDir(), mac = try tempDir()
        defer { for d in [a, b, mac] { try? FileManager.default.removeItem(at: d) } }
        let source = a.path + "/firmware.bin"
        let body = Data((0..<2_000_000).map { UInt8(truncatingIfNeeded: $0 &* 13 &+ 5) })
        try body.write(to: URL(fileURLWithPath: source))
        try Data("otro de antes".utf8).write(to: b.appendingPathComponent("firmware.bin"))
        let before = try fingerprint(source)
        let src = RecordingFileSystem(try await connect()), dst = RecordingFileSystem(try await connect())
        defer { Task { await src.close(); await dst.close() } }

        // de servidor a servidor, con MD5
        let target = b.path + "/firmware.bin"
        try await SourceGuard.remote(src, to: dst).check(source: source, target: target)
        let w = try await AtomicRemoteWriter.open(dst, target, verify: true)
        try await Transfer.copy(from: try await src.openRead(source), to: w)
        #expect(try Data(contentsOf: URL(fileURLWithPath: target)) == body)
        #expect(await w.digest == TransferDigest.hexOf(body))

        // del servidor al Mac, con MD5
        let local = mac.appendingPathComponent("firmware.bin")
        try await Transfer.copy(from: try await src.openRead(source), to: try LocalFileWriter(url: local, verify: true))
        #expect(try Data(contentsOf: local) == body)

        let after = try fingerprint(source)
        #expect(after == before)
        #expect(src.changes.isEmpty)                                             // (del origen sólo se ha leído)
        #expect(!dst.changes.contains { $0.contains(source) })
        #expect(try FileManager.default.contentsOfDirectory(atPath: a.path) == ["firmware.bin"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: b.path) == ["firmware.bin"])  // (sin .part, .old ni testigo)
    }

    /// La misma carpeta por otro camino (aquí un enlace; en la vida real, el mismo equipo con otro nombre u otro
    /// usuario): `SourceGuard` para la copia antes de escribir nada y el original queda intacto. Igual al subir del Mac
    /// a un SFTP que es el propio Mac.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: server)))
    func mismaCarpetaPorOtroCaminoNoSeCopiaEncima() async throws {
        let a = try tempDir(), links = try tempDir()
        defer { try? FileManager.default.removeItem(at: a); try? FileManager.default.removeItem(at: links) }
        let alias = links.path + "/alias"
        try FileManager.default.createSymbolicLink(atPath: alias, withDestinationPath: a.path)
        let source = a.path + "/running-config.txt"
        try Data("hostname core-01\n".utf8).write(to: URL(fileURLWithPath: source))
        let before = try fingerprint(source)
        let src = RecordingFileSystem(try await connect()), dst = RecordingFileSystem(try await connect())
        defer { Task { await src.close(); await dst.close() } }

        let target = alias + "/running-config.txt"
        await #expect(throws: RemoteError.self) { try await SourceGuard.remote(src, to: dst).check(source: source, target: target) }
        await #expect(throws: RemoteError.self) { try await SourceGuard.local(to: dst).check(source: source, target: target) }

        #expect(try fingerprint(source) == before)
        #expect(src.changes.isEmpty)
        #expect(!dst.changes.contains { $0.contains("running-config") })        // (sólo el testigo, creado y borrado)
        #expect(try FileManager.default.contentsOfDirectory(atPath: a.path) == ["running-config.txt"])

        // (carpetas distintas: sigue sin parar nada)
        let other = try tempDir()
        defer { try? FileManager.default.removeItem(at: other) }
        try await SourceGuard.remote(src, to: dst).check(source: source, target: other.path + "/running-config.txt")
        #expect(try FileManager.default.contentsOfDirectory(atPath: other.path).isEmpty)
    }

    /// SFTP sólo abre para escribir archivos nuevos: un «.part» nunca puede truncar uno que ya esté.
    @Test(.enabled(if: FileManager.default.isExecutableFile(atPath: server)))
    func escribirNoTruncaUnoQueYaExiste() async throws {
        let a = try tempDir()
        defer { try? FileManager.default.removeItem(at: a) }
        let path = a.path + "/datos.bin"
        try Data("no me trunques".utf8).write(to: URL(fileURLWithPath: path))
        let fs = try await connect()
        defer { Task { await fs.close() } }
        await #expect(throws: (any Error).self) { _ = try await fs.openWrite(path) }
        #expect(try String(contentsOfFile: path, encoding: .utf8) == "no me trunques")
    }
}

/// Un servidor que apunta todo lo que cambia (borrar, renombrar, abrir para escribir, permisos).
final class RecordingFileSystem: RemoteFileSystem, @unchecked Sendable {
    let inner: any RemoteFileSystem
    private let lock = NSLock()
    private var log: [String] = []
    init(_ inner: any RemoteFileSystem) { self.inner = inner }
    var changes: [String] { lock.withLock { log } }
    private func note(_ s: String) { lock.withLock { log.append(s) } }

    var label: String { inner.label }
    func home() async throws -> String { try await inner.home() }
    func list(_ path: String) async throws -> [RemoteEntry] { try await inner.list(path) }
    func makeDirectory(_ path: String) async throws { note("mkdir \(path)"); try await inner.makeDirectory(path) }
    func remove(_ path: String, directory: Bool) async throws { note("remove \(path)"); try await inner.remove(path, directory: directory) }
    func rename(_ from: String, to: String) async throws { note("rename \(from) → \(to)"); try await inner.rename(from, to: to) }
    func size(of path: String) async -> Int64? { await inner.size(of: path) }
    func openRead(_ path: String) async throws -> any RemoteReader { try await inner.openRead(path) }
    func openWrite(_ path: String) async throws -> any RemoteWriter { note("write \(path)"); return try await inner.openWrite(path) }
    func close() async { await inner.close() }
    func permissions(of path: String) async -> UInt32? { await inner.permissions(of: path) }
    func kind(of path: String) async -> RemoteEntry.Kind? { await inner.kind(of: path) }
    func setPermissions(_ mode: UInt32, of path: String) async throws { note("chmod \(path)"); try await inner.setPermissions(mode, of: path) }
}

@Suite struct SessionDefaultsTests {
    @Test func sesiónNuevaConTuUsuarioYPuerto() {
        let s = EditableSession.new(group: "General", name: "nueva", kind: .ssh, user: "tu.usuario")
        #expect(s.user == "tu.usuario" && s.port == "22")
        #expect(EditableSession.new(group: "G", name: "n", kind: .serial, user: "tu.usuario").user.isEmpty)
    }

    @Test func cambiarDeTipoCambiaElPuerto() {
        var s = EditableSession.new(group: "G", name: "n", user: "tu.usuario")
        s.setKind(.telnet); #expect(s.port == "23")
        s.setKind(.ftp); #expect(s.port == "21")
        s.setKind(.sftp); #expect(s.port == "22")
        s.port = "2222"
        s.setKind(.telnet); #expect(s.port == "2222")          // (un puerto propio se respeta)
    }

    @Test func puertoDeTelnetYFTPAlLeerYEscribir() {
        let f = SessionFile(text: """
            Host olt-01
                # @telnet
                HostName 192.0.2.21

            Host ftp-01
                # @tipo ftp
                HostName 192.0.2.40
                Port 2121
            """)
        #expect(f.sessions[0].port == "23" && f.sessions[1].port == "2121")
        #expect(!f.render().contains("Port 23") && f.render().contains("Port 2121"))
    }

    @Test func ordenDelExploradorSFTP() {
        var r = ConnectionRoute(title: "f", target: Endpoint(user: "tu.usuario", host: "192.0.2.30", port: 2222), transport: .sftp)
        let c = r.sftpSubsystemCommand
        #expect(c?.executable == SystemTools.ssh)
        #expect(c?.arguments.suffix(8) == ["-s", "-p", "2222", "-l", "tu.usuario", "--", "192.0.2.30", "sftp"])
        #expect(c?.arguments.contains("ClearAllForwardings=yes") == true)
        r.alias = "ficheros-01"
        #expect(r.sftpSubsystemCommand?.arguments.suffix(4) == ["-s", "--", "ficheros-01", "sftp"])
        r.transport = .ssh
        #expect(r.sftpSubsystemCommand == nil)
    }
}
