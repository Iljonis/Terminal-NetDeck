import Foundation
import Observation

/// Lo que la app pone para conectar por SFTP: la orden, su entorno y la sesión del askpass, para saldar luego las
/// contraseñas que haya dado (nil, sin askpass). Una por conexión: lo que deje una cancelada no es de la siguiente.
public struct SFTPLaunch: Sendable {
    let executable: String
    let arguments: [String]
    let environment: [String: String]
    let askpass: UUID?

    public init(executable: String, arguments: [String], environment: [String: String], askpass: UUID?) {
        self.executable = executable
        self.arguments = arguments
        self.environment = environment
        self.askpass = askpass
    }
}

/// La ventana, vista por sus exploradores: lo guardado, los avisos, las preguntas y el editor de texto.
@MainActor
public protocol RemoteBrowserHost: AnyObject {
    var status: String { get set }
    var sessions: SessionManager { get }
    var store: CredentialStore { get }
    var policy: CredentialPolicy { get }
    var ledger: CredentialLedger { get }
    var transfers: TransferCenter { get }
    /// Las contraseñas guardadas se escriben solas (Ajustes).
    var sessionAutoPassword: Bool { get }
    /// Se está renombrando una credencial: no se conecta hasta que acabe.
    var credentialsRenaming: Bool { get }
    /// Se ha guardado una contraseña: la lista del Llavero se vuelve a leer.
    func credentialsChanged()
    /// nil: el equipo no vale para ssh.
    func sftpLaunch(_ route: ConnectionRoute) throws -> SFTPLaunch?
    /// La pregunta sale en la ventana en la que se ve `browser`.
    func ask(_ question: RemoteQuestion, from browser: RemoteBrowser) async -> (button: Int, text: String)
    /// En el editor de texto (nunca la app de esa extensión: un .sh o un .bat se ejecutarían).
    func openInEditor(_ file: URL, failed: @escaping @MainActor @Sendable (String) -> Void)
    /// Vuelve a leer los exploradores de ese servidor que enseñan alguna de esas carpetas.
    func refreshBrowsers(showing dirs: Set<String>, of fs: any RemoteFileSystem, except: RemoteBrowser?)
}

/// El explorador de archivos de una pestaña SFTP/FTP (tipo Cyberduck): su conexión propia (ssh -s sftp o FTP), la
/// carpeta en la que está, lo desplegado en árbol y lo elegido. La consola sftp de la pestaña va aparte. El mismo en el Mac
/// (`RemoteBrowserView`) y en Windows (`ExploradorSFTP`), que sólo lo pintan.
@MainActor @Observable
public final class RemoteBrowser {
    public enum State: Equatable {
        case idle, connecting, connected
        /// FTP: hace falta la contraseña (con el motivo, si la guardada no ha valido).
        case needsPassword(String?)
        case failed(String)
    }

    public typealias SortKey = RemoteListing.SortKey

    /// Para el askpass (contraseñas que ha dado) y el ledger: distinto del de la consola.
    public let id = UUID()
    public let route: ConnectionRoute
    public private(set) var state = State.idle
    public private(set) var fs: (any RemoteFileSystem)?
    public private(set) var path = ""
    public private(set) var home = "/"
    public private(set) var entries: [RemoteEntry] = []
    /// Árbol: carpetas desplegadas y lo que hay dentro.
    public var expanded: Set<String> = []
    public private(set) var children: [String: [RemoteEntry]] = [:]
    public private(set) var loading: Set<String> = []
    public var selection: Set<String> = []
    /// La última fila pulsada (de ahí sale el rango con ⇧; la regla, `RemoteSelection`).
    @ObservationIgnored public var anchor: String?
    public var filter = ""
    public var showHidden = false
    public var sortKey = SortKey.name
    public var ascending = true
    /// Atrás y adelante.
    public private(set) var history = RemoteHistory()
    public var back: [String] { history.back }
    public var forward: [String] { history.forward }
    /// Lo último que ha fallado (se ve abajo, en rojo).
    public var message: String?
    /// La ventana del MD5 de un archivo (nil: cerrada).
    public var md5: MD5Check?
    @ObservationIgnored public weak var host: (any RemoteBrowserHost)?
    @ObservationIgnored private var connectTask: Task<Void, Never>?
    @ObservationIgnored private var connectionGeneration: UInt64 = 0
    @ObservationIgnored private var refreshing = false
    /// Cada carpeta que se pide abrir: la que vale es la última, acabe cuando acabe de leerse.
    @ObservationIgnored private var navigation: UInt64 = 0
    @ObservationIgnored private var refreshAgain = false
    /// El aviso que queda abajo cuando acabe el refresco (leer la carpeta lo borraría).
    @ObservationIgnored private var noteAfterRefresh: String?
    /// Hay un «mover» en marcha (soltar otra vez no lanza otro a la vez).
    @ObservationIgnored public private(set) var moving = false
    /// Una pregunta de borrar o de mover abierta (otro clic no abre otra).
    @ObservationIgnored var asking = false
    /// «Editar»: lo bajado para editar y su subida al guardarlo.
    @ObservationIgnored public private(set) var edits: RemoteEdits?

    /// El panel local del explorador de dos paneles: las carpetas de este equipo (sin conexión ni edición remota).
    public let local: LocalFileSystem?
    /// Se ha abierto otra carpeta (el panel local la recuerda para esa conexión).
    @ObservationIgnored public var onNavigate: ((String) -> Void)?

    public init(route: ConnectionRoute, host: any RemoteBrowserHost) {
        self.route = route
        self.host = host
        local = nil
        edits = RemoteEdits(browser: self)
    }

    /// El panel local, empezando en `start` (la última carpeta usada con esa conexión) o en Descargas.
    public init(localStart start: String?, host: any RemoteBrowserHost) {
        route = ConnectionRoute.local()
        self.host = host
        local = LocalFileSystem(start: start)
        edits = nil
    }

    public var isLocal: Bool { local != nil }
    /// Cómo se nombra en los avisos: «Este Mac», «Este equipo» o el de la pestaña.
    public var title: String { local?.label ?? route.title }

    /// Su pestaña ha pasado a otra ventana: los avisos y el Llavero, de ésa (la conexión sigue).
    public func retarget(_ h: any RemoteBrowserHost) { host = h }

    public var isFTP: Bool { route.transport == .ftp }
    public var user: String { host.map { FTPLogin.user(route, sessions: $0.sessions) } ?? route.target.user ?? AppPaths.userName }
    public var label: String { local?.label ?? "\(route.transport.label) \(user)@\(route.target.host)" }

    /// El punto de su pestaña.
    public var tabStatus: TabStatus {
        switch state {
        case .connected: .connected
        case .connecting, .idle: .connecting
        case .needsPassword: .needsPassword
        case .failed: .failed
        }
    }

    // MARK: conexión

    public func connect() {
        guard state != .connecting, state != .connected else { return }
        if let local {
            connectionGeneration &+= 1
            let generation = connectionGeneration
            connectTask = Task { try? await connected(local, generation: generation) }
        } else if isFTP { connectFTP(password: nil, save: nil) } else { connectSFTP() }
    }

    public func reconnect() {
        disconnect()
        connect()
    }

    public func disconnect() {
        connectionGeneration &+= 1
        closeMD5()                                   // (sin lecturas del MD5 colgadas de una conexión que se cierra)
        connectTask?.cancel()
        connectTask = nil
        if let fs { Task { await fs.close() } }
        fs = nil
        state = .idle
    }

    /// Al cerrar la pestaña (o el panel lateral con ella): la conexión y su ssh, y las copias de edición sin nada pendiente.
    public func shutdown() {
        disconnect()
        edits?.finish()
    }

    /// «Cancelar» mientras conecta: corta ya (FTP cierra el socket; SFTP termina ssh) y lo deja en «no conectado».
    public func cancelConnect() {
        guard state == .connecting else { return }
        disconnect()
        state = .failed(L("Conexión cancelada"))
    }

    private func connectSFTP() {
        guard let host else { return }
        guard !host.credentialsRenaming else { state = .failed(CredentialCenter.renamingMessage); return }
        connectionGeneration &+= 1
        let generation = connectionGeneration
        state = .connecting
        message = nil
        let launch: SFTPLaunch
        do {
            guard let l = try host.sftpLaunch(route) else {
                state = .failed(L("Equipo no válido: «\(route.target.host)»"))
                return
            }
            launch = l
        } catch {
            state = .failed(error.localizedDescription)
            return
        }
        let label = label, ledger = host.ledger, sid = launch.askpass
        DebugLog.log("explorador", "«\(route.title)» conecta: \(launch.executable) \(launch.arguments.joined(separator: " "))")
        connectTask = Task {
            do {
                let fs = try await SFTPFileSystem.connect(label: label, executable: launch.executable, arguments: launch.arguments,
                                                          environment: launch.environment)
                guard !Task.isCancelled, self.connectionGeneration == generation else {
                    if let sid {
                        _ = Askpass.takeGiven(session: sid)
                        _ = Askpass.takeSaved(session: sid)
                    }
                    await fs.close()
                    return
                }
                if let sid {
                    Askpass.takeGiven(session: sid).forEach(ledger.confirmDirect) // (sin quitar la reserva de otro contexto)
                    if let saved = Askpass.savedMessage(session: sid) { self.host?.status = saved }
                }
                try await self.connected(fs, generation: generation)
            } catch {
                let saved = sid.flatMap { Askpass.savedMessage(session: $0) }
                let cancelled = sid.map { Askpass.cancelled(session: $0) } ?? false
                // (sin entrar: se confirman las que entraron; la que no valía no se bloquea, es de la sesión)
                if let sid {
                    Askpass.settleAfterExit(session: sid, ledger: ledger) {
                        Askpass.rejection(in: [String(describing: error), error.localizedDescription])
                    }
                }
                self.fail(cancelled ? RemoteError(L("Conexión cancelada")) : error, generation: generation)
                if let saved { self.host?.status = saved }          // (después del fallo: que no lo pise)
            }
        }
    }

    /// FTP: su contraseña guardada, sin reservarla ni esperar a otras pestañas; un rechazo te la pide a ti (no se bloquea).
    public func connectFTP(password typed: String?, save: CredentialRef?) {
        guard let host, state != .connecting, state != .connected else { return }
        guard !host.credentialsRenaming else { state = .failed(CredentialCenter.renamingMessage); return }
        connectionGeneration &+= 1
        let generation = connectionGeneration
        state = .connecting
        message = nil
        let r = route, user = user, label = label
        // (FTP va sin cifrar: qué contraseñas valen lo decide `FTPLogin`)
        let candidates = FTPLogin.candidates(r, user: user, sessions: host.sessions)
        let store = host.store, ledger = host.ledger, policy = host.policy, auto = host.sessionAutoPassword
        connectTask = Task {
            var ref: CredentialRef?
            var password = typed
            if password == nil, auto,
               let found = await FTPLogin.saved(candidates, user: user, host: r.target.host, store: store, policy: policy) {
                (ref, password) = (found.ref, found.password)
            }
            guard !Task.isCancelled, self.connectionGeneration == generation else { return }    // («Cancelar» mientras se leía)
            guard let password else { self.state = .needsPassword(nil); return }
            do {
                let fs = try await FTPFileSystem.connect(label: label, host: r.target.host, port: r.target.port,
                                                         user: user, password: password)
                guard !Task.isCancelled, self.connectionGeneration == generation else { await fs.close(); return }
                if let ref { ledger.confirmDirect(ref) }
                if let save {
                    var status: String?
                    do {
                        if let saved = try await self.keep(password, as: save, for: host) {
                            ledger.reset(saved); ledger.confirmDirect(saved)
                            status = L("🔑 «\(saved.account)» guardada en el Llavero")
                        }
                    } catch { status = "✗ \(error.localizedDescription)" }
                    guard !Task.isCancelled, self.connectionGeneration == generation else { await fs.close(); return }
                    host.credentialsChanged()
                    if let status { host.status = status }
                }
                try await self.connected(fs, generation: generation)
            } catch is FTPLoginError {
                // (530: esa contraseña no vale; se te pide a ti, sin bloquearla)
                guard !Task.isCancelled, self.connectionGeneration == generation else { return }    // (cancelada: sin aviso)
                if let ref {
                    self.state = .needsPassword(L("«\(ref.account)» no ha valido: escríbela tú"))
                    host.status = L("🔑 «\(ref.account)» no ha valido: escríbela tú")
                } else {
                    self.state = .needsPassword(L("Usuario o contraseña no válidos"))
                }
            } catch {
                self.fail(error, generation: generation)
            }
        }
    }

    /// Guarda la que has escrito y devuelve con cuál se ha quedado. Si también es la de otras sesiones, antes pregunta
    /// (`SharedPassword`). nil: no se guarda.
    private func keep(_ password: String, as ref: CredentialRef, for host: any RemoteBrowserHost) async throws -> CredentialRef? {
        host.sessions.reloadIfChanged()
        let store = host.store, user = user, file = host.sessions.ownFile
        let mine = host.sessions.profile(named: route.sessionName ?? "")
        let stage = mine?.stage ?? .init(endpoint: Endpoint(user: user, host: route.target.host, port: route.target.port ?? 21), jumps: [])
        let others = host.sessions.others(using: ref, than: stage)
        if !others.isEmpty, let shared = SharedPassword(ref, others: others, stored: await store.readInBackground(ref), typed: password) {
            let own = mine.flatMap { SharedPassword.canOwn($0.name, in: file) ? $0 : nil }
            let buttons = [own.map { L("Sólo en «\($0.displayName)»") }, L("Cambiarla en todas"), L("No guardarla")].compactMap { $0 }
            let answer = await host.ask(.init(shared.question, buttons: buttons, destructive: buttons.count - 2), from: self).button
            guard answer < buttons.count - 1 else { return nil }
            if answer == 0, let own {
                defer { host.sessions.reloadIfChanged() }
                return try await withCheckedThrowingContinuation { done in
                    DispatchQueue.global(qos: .userInitiated).async {
                        done.resume(with: Result { try shared.give(password, user: user, to: own.name, store: store, in: file) })
                    }
                }
            }
        }
        try await store.saveInBackground(password, for: ref)
        return ref
    }

    /// Dónde guardar la contraseña FTP que se escribe: la con nombre de la sesión o la de usuario@equipo.
    public var saveTarget: CredentialRef {
        host.map { FTPLogin.saveTarget(route, user: user, sessions: $0.sessions) } ?? .device(user, route.target.host)
    }

    private func connected(_ fs: any RemoteFileSystem, generation: UInt64) async throws {
        guard !Task.isCancelled, connectionGeneration == generation else { await fs.close(); return }
        let remoteHome = (try? await fs.home()) ?? "/"
        guard !Task.isCancelled, connectionGeneration == generation else { await fs.close(); return }
        self.fs = fs
        home = remoteHome
        #if !os(Windows)                              // (allí la carpeta de las capturas se le pasa al servidor de prueba)
        if ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] != nil,
           let d = ProcessInfo.processInfo.environment["NETDECK_SFTP_DIR"] { home = d }    // (capturas)
        #endif
        state = .connected
        if let local {
            await go(local.startFolder(), record: false)
            return
        }
        DebugLog.log("explorador", "«\(route.title)» conectado en \(home)")
        await go(home, record: false)
    }

    private func fail(_ e: Error, generation: UInt64) {
        guard !Task.isCancelled, connectionGeneration == generation else { return }
        let text = e.localizedDescription
        state = .failed(text)
        ErrorLog.error("explorador", "«\(route.title)»: \(text)")
    }

    // MARK: navegar

    public func open(_ p: String) { Task { await go(p) } }

    /// Capturas (NETDECK_SNAPSHOT): el dueño de los archivos de ejemplo es tu usuario (los sirve el
    /// sftp-server local); en la imagen, «tu.usuario».
    nonisolated static func forSnapshot(_ list: [RemoteEntry]) -> [RemoteEntry] {
        guard ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] != nil else { return list }
        return list.map { var e = $0; e.owner = e.owner.map { _ in "tu.usuario" }; e.group = e.group.map { _ in "staff" }; return e }
    }

    public func go(_ p: String, record: Bool = true) async {
        navigation &+= 1
        let asked = navigation
        await read(p, record: record) { self.navigation == asked }
    }

    /// Lee la carpeta `p` y la enseña si, al llegar, sigue haciendo falta (`wanted`).
    private func read(_ p: String, record: Bool, wanted: () -> Bool) async {
        guard let fs else { return }
        let generation = connectionGeneration
        do {
            let list = try await fs.list(p)
            guard !Task.isCancelled, connectionGeneration == generation, self.fs === fs, wanted() else { return }
            if record { history.visit(from: path, to: p) }
            if path != p {
                onNavigate?(p)
                selection = []
            }
            path = p
            entries = Self.forSnapshot(list)
            expanded = []
            children = [:]
            message = nil
        } catch {
            guard !Task.isCancelled, connectionGeneration == generation, self.fs === fs else { return }
            message = "✗ \(error.localizedDescription)"
            if (error as? RemoteError)?.lost == true { state = .failed(error.localizedDescription) }
        }
    }

    public func goBack() {
        guard let p = history.goBack(from: path) else { return }
        Task { await go(p, record: false) }
    }

    public func goForward() {
        guard let p = history.goForward(from: path) else { return }
        Task { await go(p, record: false) }
    }

    public func goUp() { if path != "/" { open(RemotePath.parent(path)) } }

    /// Vuelve a leer la carpeta y lo desplegado (nada de lo de antes se reutiliza), sin perder lo elegido que siga.
    /// Si llega otro mientras tanto (las copias refrescan a menudo), se hace uno más al acabar, no varios a la vez.
    /// `note`: el aviso que se deja abajo al acabar (el error de borrar o mover).
    public func refresh(note: String? = nil) {
        if let note { noteAfterRefresh = note }
        guard !refreshing else { refreshAgain = true; return }
        refreshing = true
        let open = expanded, folder = path
        Task {
            await read(folder, record: false) { self.path == folder }
            // (sólo las que siguen ahí: una carpeta movida o borrada no se vuelve a pedir ni da error)
            for p in open.sorted() where entries.contains(where: { $0.path == p })
                || children.values.contains(where: { $0.contains { $0.path == p } }) { await expand(p) }
            let present = Set(entries.map(\.path)).union(children.values.joined().map(\.path))
            selection.formIntersection(present)
            refreshing = false
            if refreshAgain {
                refreshAgain = false
                refresh()
            } else if let note = noteAfterRefresh {
                noteAfterRefresh = nil
                message = note
            }
        }
    }

    /// ¿Se ve aquí lo que se copie a `dir` de `other`? (el mismo servidor y esa carpeta, abierta o desplegada)
    public func shows(_ dir: String, of other: any RemoteFileSystem) -> Bool {
        guard state == .connected, let fs, fs.isSameServer(as: other) else { return false }
        return path == dir || expanded.contains(dir)
    }

    public func toggle(_ e: RemoteEntry) {
        if expanded.contains(e.path) {
            expanded.remove(e.path)
        } else {
            Task { await expand(e.path) }
        }
    }

    private func expand(_ p: String) async {
        guard let fs else { return }
        loading.insert(p)
        defer { loading.remove(p) }
        do {
            children[p] = try await fs.list(p)
            expanded.insert(p)
        } catch {
            message = "✗ \(RemotePath.name(p)): \(error.localizedDescription)"
        }
    }

    // MARK: lo que se ve

    /// Ocultos, filtro y orden: la regla, de `RemoteListing`.
    private var listing: RemoteListing {
        RemoteListing(filter: filter, showHidden: showHidden, sortKey: sortKey, ascending: ascending)
    }

    /// Filas del árbol: (entrada, nivel), en orden, con el filtro y lo oculto.
    public var rows: [(entry: RemoteEntry, depth: Int)] { listing.tree(entries, expanded: expanded, children: children) }

    public func sort(by k: SortKey) {
        var l = listing
        l.sort(by: k)
        (sortKey, ascending) = (l.sortKey, l.ascending)
    }

    public var selectedEntries: [RemoteEntry] { rows.map(\.entry).filter { selection.contains($0.path) } }

    // MARK: cambios

    public func makeFolder(_ name: String) {
        guard let fs, RemotePath.isValidName(name) else { message = L("✗ Nombre no válido"); return }
        let p = RemotePath.join(path, name)
        Task {
            do { try await RemoteOps.withTimeout(RemoteOps.callTimeout) { try await fs.makeDirectory(p) }; refresh() } catch {
                message = "✗ \(error.localizedDescription)"
            }
        }
    }

    /// «Calcular / ver MD5»: se lee el archivo entero del servidor (por su conexión de lectura: se puede seguir
    /// navegando) y se abre la ventana con el resultado. Una sola ventana y una sola lectura por explorador: pedirlo
    /// otra vez para el mismo archivo no relee nada (salvo que haya fallado); para otro, cancela la anterior. Cerrar
    /// la ventana (o la pestaña) cancela la lectura y cierra el archivo en el servidor.
    public func computeMD5(_ e: RemoteEntry) {
        guard let fs, state == .connected, !e.isDirectory else { return }
        if let open = md5, open.entry.path == e.path, open.failure == nil { return }
        closeMD5()
        let check = MD5Check(entry: e)
        md5 = check
        let label = label
        check.task = Task { [weak self] in
            defer { check.task = nil }
            do {
                let hash = try await TransferDigest.of(try await fs.openRead(e.path)) { n in
                    Task { @MainActor in if n > check.read { check.read = n } }
                }
                guard !Task.isCancelled, self?.md5 === check else { return }
                check.state = .done(hash)
                DebugLog.log("md5", "\(label):\(e.path) = \(hash)")
            } catch {
                guard !Task.isCancelled, self?.md5 === check else { return }
                check.state = .failed(error.localizedDescription)
                ErrorLog.error("md5", "\(label):\(e.path): \(error.localizedDescription)")
            }
        }
    }

    public func closeMD5() {
        md5?.cancel()
        md5 = nil
    }

    public func rename(_ e: RemoteEntry, to name: String) {
        guard let fs, RemotePath.isValidName(name), name != e.name else { if name != e.name { message = L("✗ Nombre no válido") }; return }
        Task {
            do { try await RemoteOps.rename(fs, e, to: name); refresh() } catch {
                message = "✗ \(error.localizedDescription)"
            }
        }
    }

    /// Borra en segundo plano (la ventana sigue respondiendo), con tope por petición; se ve «Borrando…» mientras dura.
    public func delete(_ list: [RemoteEntry]) {
        guard let fs else { return }
        message = list.count == 1 ? L("Borrando «\(list[0].name)»…") : L("Borrando \(list.count) elementos…")
        Task {
            var failed = false
            for e in list {
                do { try await RemoteOps.removeRecursively(fs, e, timeout: RemoteOps.callTimeout) } catch {
                    message = "✗ \(e.name): \(error.localizedDescription)"
                    ErrorLog.error("explorador", "«\(route.title)»: no se ha podido borrar \(e.name): \(error.localizedDescription)")
                    failed = true
                    break
                }
            }
            if !failed { message = nil }
            refresh(note: failed ? message : nil)
        }
    }

    /// Mover dentro de este servidor (arrastrar a una carpeta o «Mover a…»): `rename` en el servidor, nada se copia.
    /// Uno cada vez; al acabar, un solo refresco de este explorador y de los otros de este servidor que enseñen el
    /// origen o el destino (lo movido sigue elegido).
    public func move(_ list: [RemoteEntry], to dir: String) {
        guard let fs, state == .connected, !moving, !list.isEmpty else { return }
        guard let dir = RemoteOps.cleanDirectory(dir) else { message = L("✗ Carpeta de destino no válida"); return }
        let list = list.filter { RemoteOps.moveProblem($0, to: dir) != .sameFolder }
        guard !list.isEmpty else { return }
        moving = true
        message = list.count == 1 ? L("Moviendo «\(list[0].name)»…") : L("Moviendo \(list.count) elementos…")
        let from = Set(list.map { RemotePath.parent($0.path) })
        Task {
            var note: String?
            do {
                let moved = try await RemoteOps.move(fs, list, to: dir)
                DebugLog.log("explorador", "«\(route.title)» mueve \(moved.count) a \(dir)")
                message = nil
                selection = Set(moved)
            } catch {
                note = "✗ \(error.localizedDescription)"
                ErrorLog.error("explorador", "«\(route.title)»: no se ha podido mover a \(dir): \(error.localizedDescription)")
            }
            moving = false
            refresh(note: note)
            host?.refreshBrowsers(showing: from.union([dir]), of: fs, except: self)
        }
    }
}

// MARK: - MD5

/// El MD5 de un archivo del servidor: calculándose (con lo leído), hecho o fallido.
@MainActor @Observable
public final class MD5Check {
    public enum State: Equatable { case computing, done(String), failed(String) }

    public let entry: RemoteEntry
    public var state = State.computing
    public var read: Int64 = 0
    /// Lo pegado en «Comparar con MD5 conocido».
    public var expected = ""
    @ObservationIgnored public var task: Task<Void, Never>?

    public init(entry: RemoteEntry) { self.entry = entry }

    public var hash: String? { if case .done(let h) = state { h } else { nil } }
    public var fraction: Double? { TransferDigest.fraction(read: read, size: entry.size) }
    /// nil: no hay nada que comparar todavía (o lo pegado no lleva un MD5).
    public var matches: Bool? { TransferDigest.verdict(expected, hash: hash) }

    public var failure: String? { if case .failed(let m) = state { m } else { nil } }

    public func cancel() {
        task?.cancel()
        task = nil
    }
}
