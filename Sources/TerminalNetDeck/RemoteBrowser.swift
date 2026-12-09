import AppKit
import NetDeckCore
import Observation

/// El explorador de archivos de una pestaña SFTP/FTP (tipo Cyberduck): su conexión propia (ssh -s sftp o FTP), la
/// carpeta en la que está, lo desplegado en árbol y lo elegido. La consola sftp de la pestaña va aparte.
@MainActor @Observable
final class RemoteBrowser {
    enum State: Equatable {
        case idle, connecting, connected
        /// FTP: hace falta la contraseña (con el motivo, si la guardada no ha valido).
        case needsPassword(String?)
        case failed(String)
    }

    typealias SortKey = RemoteListing.SortKey

    /// Para el askpass (contraseñas que ha dado) y el ledger: distinto del de la consola.
    let id = UUID()
    let route: ConnectionRoute
    private(set) var state = State.idle
    private(set) var fs: (any RemoteFileSystem)?
    private(set) var path = ""
    private(set) var home = "/"
    private(set) var entries: [RemoteEntry] = []
    /// Árbol: carpetas desplegadas y lo que hay dentro.
    var expanded: Set<String> = []
    private(set) var children: [String: [RemoteEntry]] = [:]
    private(set) var loading: Set<String> = []
    var selection: Set<String> = []
    /// La última fila pulsada (de ahí sale el rango con ⇧; la regla, `RemoteSelection` del núcleo).
    @ObservationIgnored var anchor: String?
    var filter = ""
    var showHidden = false
    var sortKey = SortKey.name
    var ascending = true
    /// Atrás y adelante (la regla, del núcleo: la misma en Windows).
    private(set) var history = RemoteHistory()
    var back: [String] { history.back }
    var forward: [String] { history.forward }
    /// Lo último que ha fallado (se ve abajo, en rojo).
    var message: String?
    /// La ventana del MD5 de un archivo (nil: cerrada).
    var md5: MD5Check?
    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private var connectTask: Task<Void, Never>?
    @ObservationIgnored private var connectionGeneration: UInt64 = 0
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var refreshAgain = false
    /// El aviso que queda abajo cuando acabe el refresco (leer la carpeta lo borraría).
    @ObservationIgnored private var noteAfterRefresh: String?
    /// Hay un «mover» en marcha (soltar otra vez no lanza otro a la vez).
    @ObservationIgnored private(set) var moving = false
    /// «Editar»: lo bajado para editar y su subida al guardarlo.
    @ObservationIgnored private(set) var edits: RemoteEdits?

    /// El panel local del explorador de dos paneles: las carpetas del Mac (sin conexión ni edición remota).
    let local: LocalFileSystem?
    /// Se ha abierto otra carpeta (el panel local la recuerda para esa conexión).
    @ObservationIgnored var onNavigate: ((String) -> Void)?

    init(route: ConnectionRoute, model: AppModel) {
        self.route = route
        self.model = model
        local = nil
        edits = RemoteEdits(browser: self)
    }

    /// El panel local, empezando en `start` (la última carpeta usada con esa conexión) o en Descargas.
    init(localStart start: String?, model: AppModel) {
        route = ConnectionRoute.local()
        self.model = model
        local = LocalFileSystem(start: start)
        edits = nil
    }

    var isLocal: Bool { local != nil }
    /// Cómo se nombra en los avisos: «Este Mac» o el de la pestaña.
    var title: String { local?.label ?? route.title }

    /// Su pestaña ha pasado a otra ventana: los avisos y el Llavero, de ésa (la conexión sigue).
    func retarget(_ m: AppModel) { model = m }

    var isFTP: Bool { route.transport == .ftp }
    var user: String { model.map { FTPLogin.user(route, sessions: $0.sessions) } ?? route.target.user ?? AppPaths.userName }
    var label: String { local?.label ?? "\(route.transport.label) \(user)@\(route.target.host)" }

    // MARK: conexión

    func connect() {
        guard state != .connecting, state != .connected else { return }
        if let local {
            connectionGeneration &+= 1
            let generation = connectionGeneration
            connectTask = Task { try? await connected(local, generation: generation) }
        } else if isFTP { connectFTP(password: nil, save: nil) } else { connectSFTP() }
    }

    func reconnect() {
        disconnect()
        connect()
    }

    func disconnect() {
        connectionGeneration &+= 1
        closeMD5()                                   // (sin lecturas del MD5 colgadas de una conexión que se cierra)
        connectTask?.cancel()
        connectTask = nil
        if let fs { Task { await fs.close() } }
        fs = nil
        state = .idle
    }

    /// Al cerrar la pestaña (o el panel lateral con ella): la conexión y su ssh, y las copias de edición sin nada pendiente.
    func shutdown() {
        disconnect()
        edits?.finish()
    }

    /// «Cancelar» mientras conecta: corta ya (FTP cierra el socket; SFTP termina ssh) y lo deja en «no conectado».
    func cancelConnect() {
        guard state == .connecting else { return }
        disconnect()
        state = .failed(L("Conexión cancelada"))
    }

    private func connectSFTP() {
        guard let model else { return }
        guard !model.core.renamingCredential else { state = .failed(L("Espera a que termine el renombrado de la credencial")); return }
        connectionGeneration &+= 1
        let generation = connectionGeneration
        state = .connecting
        message = nil
        let r = route
        // (desarrollo y capturas: NETDECK_SFTP_SERVER habla SFTP directamente, sin ssh ni red)
        let dev = ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] != nil
            ? ProcessInfo.processInfo.environment["NETDECK_SFTP_SERVER"] : nil
        guard let cmd = dev.map({ ($0, [String]()) }) ?? r.sftpSubsystemCommand(sharing: AppSettings.jumpSharing, configFile: AppSettings.sshConfigFile) else {
            state = .failed(L("Equipo no válido: «\(r.target.host)»"))
            return
        }
        var env = TerminalEnvironment.prepare(ProcessInfo.processInfo.environment, forSSH: true,
                                              sendLocale: UserDefaults.standard.bool(forKey: AppSettings.sendLocaleKey))
        env[Askpass.flag] = nil
        // (una por conexión: lo que deje el askpass de una que se cancela no se atribuye a la siguiente)
        let sid = UUID()
        env.merge(Askpass.environment(executable: Bundle.main.executablePath ?? CommandLine.arguments[0],
                                      configPath: model.settings.sshConfigURL.path, session: sid,
                                      manual: !model.settings.sessionAutoPassword, profile: r.sessionName, route: r)) { $1 }
        let label = label, ledger = model.ledger
        DebugLog.log("explorador", "«\(r.title)» conecta: \(cmd.0) \(cmd.1.joined(separator: " "))")
        connectTask = Task {
            do {
                let fs = try await SFTPFileSystem.connect(label: label, executable: cmd.0, arguments: cmd.1, environment: env)
                guard !Task.isCancelled, self.connectionGeneration == generation else {
                    _ = Askpass.takeGiven(session: sid)
                    _ = Askpass.takeSaved(session: sid)
                    await fs.close()
                    return
                }
                Askpass.takeGiven(session: sid).forEach(ledger.confirmDirect) // (sin quitar la reserva de otro contexto)
                if let saved = Self.savedMessage(sid) { self.model?.status = saved }
                try await self.connected(fs, generation: generation)
            } catch {
                let saved = Self.savedMessage(sid)
                // (sin entrar: se confirman las que entraron; la que no valía no se bloquea, es de la sesión)
                Askpass.settleAfterExit(session: sid, ledger: ledger) {
                    Askpass.rejection(in: [String(describing: error), error.localizedDescription])
                }
                self.fail(error, generation: generation)
                if let saved { self.model?.status = saved }          // (después del fallo: que no lo pise)
            }
        }
    }

    /// Lo que guardó (o no) el askpass de la ventana, en un solo aviso para la barra de estado (el askpass no puede
    /// esperar a un clic); nil si no guardó nada.
    private static func savedMessage(_ sid: UUID) -> String? {
        let lines = Askpass.takeSaved(session: sid).map {
            $0.ok ? L("🔑 Guardada en el Llavero: «\($0.ref.account)»") : L("🔑 No se ha podido guardar en el Llavero «\($0.ref.account)»")
        }
        return lines.isEmpty ? nil : lines.joined(separator: " · ")
    }

    /// FTP: su contraseña guardada, sin reservarla ni esperar a otras pestañas; un rechazo te la pide a ti (no se bloquea).
    func connectFTP(password typed: String?, save: CredentialRef?) {
        guard let model, state != .connecting, state != .connected else { return }
        guard !model.core.renamingCredential else { state = .failed(L("Espera a que termine el renombrado de la credencial")); return }
        connectionGeneration &+= 1
        let generation = connectionGeneration
        state = .connecting
        message = nil
        let r = route, user = user, label = label
        // (FTP va sin cifrar: qué contraseñas valen lo decide el núcleo, igual que en Windows)
        let candidates = FTPLogin.candidates(r, user: user, sessions: model.sessions)
        let store = model.store, ledger = model.ledger, policy = model.policy, auto = model.settings.sessionAutoPassword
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
                    var saved: String?
                    do {
                        try await store.saveInBackground(password, for: save)
                        ledger.reset(save); ledger.confirmDirect(save)
                    } catch { saved = error.localizedDescription }
                    guard !Task.isCancelled, self.connectionGeneration == generation else { await fs.close(); return }
                    model.keychainRevision += 1
                    if let saved { model.status = "✗ \(saved)" } else { model.status = L("🔑 «\(save.account)» guardada en el Llavero") }
                }
                try await self.connected(fs, generation: generation)
            } catch is FTPLoginError {
                // (530: esa contraseña no vale; se te pide a ti, sin bloquearla)
                guard !Task.isCancelled, self.connectionGeneration == generation else { return }    // (cancelada: sin aviso)
                if let ref {
                    self.state = .needsPassword(L("«\(ref.account)» no ha valido: escríbela tú"))
                    model.status = L("🔑 «\(ref.account)» no ha valido: escríbela tú")
                } else {
                    self.state = .needsPassword(L("Usuario o contraseña no válidos"))
                }
            } catch {
                self.fail(error, generation: generation)
            }
        }
    }

    /// Dónde guardar la contraseña FTP que se escribe: la con nombre de la sesión o la de usuario@equipo.
    var saveTarget: CredentialRef {
        model.map { FTPLogin.saveTarget(route, user: user, sessions: $0.sessions) } ?? .device(user, route.target.host)
    }

    private func connected(_ fs: any RemoteFileSystem, generation: UInt64) async throws {
        guard !Task.isCancelled, connectionGeneration == generation else { await fs.close(); return }
        let remoteHome = (try? await fs.home()) ?? "/"
        guard !Task.isCancelled, connectionGeneration == generation else { await fs.close(); return }
        self.fs = fs
        home = remoteHome
        if ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] != nil,
           let d = ProcessInfo.processInfo.environment["NETDECK_SFTP_DIR"] { home = d }    // (capturas)
        state = .connected
        if let local {
            await go(local.start, record: false)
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

    func open(_ p: String) { Task { await go(p) } }

    /// Capturas (NETDECK_SNAPSHOT): el dueño de los archivos de ejemplo es tu usuario del Mac (los sirve el
    /// sftp-server local); en la imagen, «tu.usuario».
    nonisolated static func forSnapshot(_ list: [RemoteEntry]) -> [RemoteEntry] {
        guard ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] != nil else { return list }
        return list.map { var e = $0; e.owner = e.owner.map { _ in "tu.usuario" }; e.group = e.group.map { _ in "staff" }; return e }
    }

    func go(_ p: String, record: Bool = true) async {
        guard let fs else { return }
        let generation = connectionGeneration
        do {
            let list = try await fs.list(p)
            guard !Task.isCancelled, connectionGeneration == generation, self.fs === fs else { return }
            if record { history.visit(from: path, to: p) }
            if path != p { onNavigate?(p) }
            path = p
            entries = Self.forSnapshot(list)
            selection = []
            expanded = []
            children = [:]
            message = nil
        } catch {
            guard !Task.isCancelled, connectionGeneration == generation, self.fs === fs else { return }
            message = "✗ \(error.localizedDescription)"
            if isConnectionLost(error) { state = .failed(error.localizedDescription) }
        }
    }

    func goBack() {
        guard let p = history.goBack(from: path) else { return }
        Task { await go(p, record: false) }
    }

    func goForward() {
        guard let p = history.goForward(from: path) else { return }
        Task { await go(p, record: false) }
    }

    func goUp() { if path != "/" { open(RemotePath.parent(path)) } }

    /// Vuelve a leer la carpeta y lo desplegado (nada de lo de antes se reutiliza), sin perder lo elegido que siga.
    /// Si llega otro mientras tanto (las copias refrescan a menudo), se hace uno más al acabar, no varios a la vez.
    /// `note`: el aviso que se deja abajo al acabar (el error de borrar o mover).
    func refresh(note: String? = nil) {
        if let note { noteAfterRefresh = note }
        guard !refreshing else { refreshAgain = true; return }
        refreshing = true
        let open = expanded, chosen = selection
        Task {
            await go(path, record: false)
            // (sólo las que siguen ahí: una carpeta movida o borrada no se vuelve a pedir ni da error)
            for p in open.sorted() where entries.contains(where: { $0.path == p })
                || children.values.contains(where: { $0.contains { $0.path == p } }) { await expand(p) }
            let present = Set(entries.map(\.path)).union(children.values.joined().map(\.path))
            selection = chosen.intersection(present)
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
    func shows(_ dir: String, of other: any RemoteFileSystem) -> Bool {
        guard state == .connected, let fs, fs === other || fs.label == other.label else { return false }
        return path == dir || expanded.contains(dir)
    }

    func toggle(_ e: RemoteEntry) {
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

    private func isConnectionLost(_ e: Error) -> Bool {
        let t = e.localizedDescription
        return t == L("Se ha perdido la conexión") || t == L("Se ha cerrado la conexión") || t == L("Conexión cerrada")
    }

    // MARK: lo que se ve

    /// Ocultos, filtro y orden: la regla es la del núcleo (la misma en Windows).
    private var listing: RemoteListing {
        RemoteListing(filter: filter, showHidden: showHidden, sortKey: sortKey, ascending: ascending)
    }

    /// Filas del árbol: (entrada, nivel), en orden, con el filtro y lo oculto.
    var rows: [(entry: RemoteEntry, depth: Int)] { listing.tree(entries, expanded: expanded, children: children) }

    func sort(by k: SortKey) {
        var l = listing
        l.sort(by: k)
        (sortKey, ascending) = (l.sortKey, l.ascending)
    }

    var selectedEntries: [RemoteEntry] { rows.map(\.entry).filter { selection.contains($0.path) } }

    /// Lo que hay en una carpeta (de lo ya leído): para avisar antes de pisar algo.
    func known(in dir: String) -> [RemoteEntry]? { dir == path ? entries : children[dir] }

    // MARK: cambios

    func makeFolder(_ name: String) {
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
    func computeMD5(_ e: RemoteEntry) {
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

    func closeMD5() {
        md5?.cancel()
        md5 = nil
    }

    func rename(_ e: RemoteEntry, to name: String) {
        guard let fs, RemotePath.isValidName(name), name != e.name else { if name != e.name { message = L("✗ Nombre no válido") }; return }
        let to = RemotePath.join(RemotePath.parent(e.path), name)
        Task {
            do { try await RemoteOps.withTimeout(RemoteOps.callTimeout) { try await fs.rename(e.path, to: to) }; refresh() } catch {
                message = "✗ \(error.localizedDescription)"
            }
        }
    }

    /// Borra en segundo plano (la ventana sigue respondiendo), con tope por petición; se ve «Borrando…» mientras dura.
    func delete(_ list: [RemoteEntry]) {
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
    func move(_ list: [RemoteEntry], to dir: String) {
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
            model?.refreshBrowsers(showing: from.union([dir]), of: fs, except: self)
        }
    }
}

// MARK: - MD5

/// El MD5 de un archivo del servidor: calculándose (con lo leído), hecho o fallido.
@MainActor @Observable
final class MD5Check {
    enum State: Equatable { case computing, done(String), failed(String) }

    let entry: RemoteEntry
    var state = State.computing
    var read: Int64 = 0
    /// Lo pegado en «Comparar con MD5 conocido».
    var expected = ""
    @ObservationIgnored var task: Task<Void, Never>?

    init(entry: RemoteEntry) { self.entry = entry }

    var hash: String? { if case .done(let h) = state { h } else { nil } }
    var fraction: Double? { entry.size.map { $0 > 0 ? min(1, Double(read) / Double($0)) : 1 } }
    /// nil: no hay nada que comparar todavía (o lo pegado no lleva un MD5).
    var matches: Bool? {
        guard let hash, let want = TransferDigest.extract(expected) else { return nil }
        return want == hash
    }

    var failure: String? { if case .failed(let m) = state { m } else { nil } }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

// MARK: - transferencias

/// Una copia en curso (o acabada): de un servidor a otro (en memoria), del servidor al Mac o del Mac al servidor.
/// Lo que cuenta y su texto, del núcleo (`TransferStatus`: lo mismo en Windows).
@MainActor @Observable
final class TransferJob: Identifiable {
    typealias State = TransferState

    let id = UUID()
    let title: String
    let from: String
    let to: String
    var status = TransferStatus()
    @ObservationIgnored var task: Task<Void, Never>?

    init(title: String, from: String, to: String) {
        self.title = title
        self.from = from
        self.to = to
    }

    var state: State {
        get { status.state }
        set { status.state = newValue }
    }
    var done: Int64 { status.done }
    var files: Int { status.files }
    var fraction: Double? { status.fraction }
    var finished: Bool { status.finished }

    func cancel() { task?.cancel() }

    /// Lo que cuenta la copia, llevado al hilo principal.
    nonisolated var report: TransferReport {
        TransferReport(planned: { n in await MainActor.run { self.status.total = n } },
                       copied: { n in Task { @MainActor in self.status.done = max(self.status.done, n) } },
                       fileDone: { n, verified in await MainActor.run { self.status.finishedFile(upTo: n, verified: verified) } })
    }
}

/// Refresca el destino entre archivo y archivo, como mucho cada `TransferCenter.showEvery` (las copias de muchos
/// archivos pequeños no se pasan el rato listando).
nonisolated private final class ShowCopied: @unchecked Sendable {
    private let clock = ContinuousClock()
    private var last: ContinuousClock.Instant
    private let show: @MainActor () -> Void

    init(_ show: @escaping @MainActor () -> Void) {
        self.show = show
        last = clock.now
    }

    /// (sólo desde la tarea de la copia, una cosa detrás de otra)
    func tick() async {
        guard clock.now - last >= TransferCenter.showEvery else { return }
        last = clock.now
        await show()
    }
}

/// Las copias de todas las pestañas (se ven en la parte de abajo de cualquier explorador). Copiar y contar lo hace el
/// núcleo (`TransferRun`, el mismo que en Windows); aquí se lanzan, se cancelan y se guardan.
@MainActor @Observable
final class TransferCenter {
    private(set) var jobs: [TransferJob] = []
    /// ¿Comprobar el MD5 de cada archivo al acabar? (lo pone la app con el ajuste)
    @ObservationIgnored var verify: () -> Bool = { true }
    /// Que se vea lo copiado: refrescar los exploradores de ese servidor que enseñan esa carpeta (lo pone la app).
    /// Al acabar cada copia (bien, mal o cancelada) y, en las largas, cada `showEvery` entre archivo y archivo.
    @ObservationIgnored var showCopied: ((any RemoteFileSystem, String) -> Void)?
    nonisolated static let showEvery: Duration = .seconds(2)

    var active: Int { jobs.filter { !$0.finished }.count }

    func clearFinished() { jobs.removeAll { $0.finished } }

    /// Entre dos servidores (o el mismo, o el panel local y un servidor): lectura y escritura a la vez, en memoria; nada
    /// pasa por el disco del Mac. `names`: con qué nombre va cada uno (`TransferNames.plan`; nil, se salta).
    func bridge(_ entries: [RemoteEntry], from src: any RemoteFileSystem, to dst: any RemoteFileSystem, dir: String,
                names: [String: String?] = [:]) {
        let job = TransferJob(title: entries.count == 1 ? entries[0].name : L("\(entries.count) elementos"),
                              from: src.label, to: "\(dst.label):\(dir)")
        let verify = verify()
        let shown = ShowCopied { [weak self] in self?.showCopied?(dst, dir) }   // (aquí: la copia no retiene `self`)
        run(job, destination: (dst, dir)) { job in
            var report = job.report
            report.between = { await shown.tick() }
            try await TransferRun.bridge(entries, from: src, to: dst, dir: dir, names: names, verify: verify, report: report)
        }
    }

    /// Del servidor a una carpeta del Mac (sin pisar nada: «nombre 2.ext» si ya existe).
    func download(_ entries: [RemoteEntry], from src: any RemoteFileSystem, to folder: URL) {
        let job = TransferJob(title: entries.count == 1 ? entries[0].name : L("\(entries.count) elementos"),
                              from: src.label, to: AppPaths.tilde(folder.path))
        let verify = verify()
        run(job, destination: nil) { job in
            try await TransferRun.download(entries, from: src, to: folder, verify: verify, report: job.report)
        }
    }

    /// Del Mac al servidor (archivos o carpetas enteras).
    func upload(_ urls: [URL], to dst: any RemoteFileSystem, dir: String) {
        let job = TransferJob(title: urls.count == 1 ? urls[0].lastPathComponent : L("\(urls.count) elementos"),
                              from: L("Este Mac"), to: "\(dst.label):\(dir)")
        let verify = verify()
        let shown = ShowCopied { [weak self] in self?.showCopied?(dst, dir) }
        run(job, destination: (dst, dir)) { job in
            var report = job.report
            report.between = { await shown.tick() }
            try await TransferRun.upload(urls, to: dst, dir: dir, verify: verify, report: report)
        }
    }

    private func run(_ job: TransferJob, destination: (fs: any RemoteFileSystem, dir: String)?,
                     _ body: @escaping @Sendable (TransferJob) async throws -> Void) {
        jobs.insert(job, at: 0)
        TransferQueue.trim(&jobs) { $0.finished }      // (como mucho 30: fuera las acabadas más antiguas)
        DebugLog.log("transferencia", "«\(job.title)»: \(job.from) → \(job.to)")
        job.state = .running
        job.status.started = Date()
        job.task = Task {
            do {
                try await body(job)
                job.state = .done
                DebugLog.log("transferencia", "«\(job.title)» acabada (\(job.files) archivos, \(job.done) bytes)")
            } catch {
                job.state = Task.isCancelled ? .cancelled : .failed(error.localizedDescription)
                if !Task.isCancelled { ErrorLog.error("transferencia", "«\(job.title)» \(job.from) → \(job.to): \(error.localizedDescription)") }
            }
            if let d = destination { showCopied?(d.fs, d.dir) }
        }
    }
}
