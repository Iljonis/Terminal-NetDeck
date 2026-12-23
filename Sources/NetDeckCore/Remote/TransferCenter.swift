import Foundation
import Observation

/// Una copia en curso (o acabada): de un servidor a otro (en memoria), del servidor a este equipo o al revés.
@MainActor @Observable
public final class TransferJob: Identifiable {
    public typealias State = TransferState

    public let id = UUID()
    public let title: String
    public let from: String
    public let to: String
    public var status = TransferStatus()
    @ObservationIgnored public var task: Task<Void, Never>?

    public init(title: String, from: String, to: String) {
        self.title = title
        self.from = from
        self.to = to
    }

    public var state: State {
        get { status.state }
        set { status.state = newValue }
    }
    public var done: Int64 { status.done }
    public var files: Int { status.files }
    public var finished: Bool { status.finished }

    public func cancel() { task?.cancel() }

    /// Lo que cuenta la copia, llevado al hilo principal.
    public nonisolated var report: TransferReport {
        TransferReport(planned: { n in await MainActor.run { self.status.total = n } },
                       copied: { n in Task { @MainActor in self.status.done = max(self.status.done, n) } },
                       fileDone: { n, verified in await MainActor.run { self.status.finishedFile(upTo: n, verified: verified) } })
    }
}

/// Refresca el destino entre archivo y archivo, como mucho cada `TransferCenter.showEvery` (las copias de muchos
/// archivos pequeños no se pasan el rato listando).
private final class ShowCopied: @unchecked Sendable {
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

/// Las copias de todas las pestañas (se ven en la parte de abajo de cualquier explorador), en las dos apps. Copiar y
/// contar lo hace `TransferRun`; aquí se lanzan, se cancelan y se guardan.
@MainActor @Observable
public final class TransferCenter {
    public private(set) var jobs: [TransferJob] = []
    /// ¿Comprobar el MD5 de cada archivo al acabar? (lo pone la app con el ajuste)
    @ObservationIgnored public var verify: () -> Bool = { true }
    /// Que se vea lo copiado: refrescar los exploradores de ese servidor que enseñan esa carpeta (lo pone la app).
    /// Al acabar cada copia (bien, mal o cancelada) y, en las largas, cada `showEvery` entre archivo y archivo.
    @ObservationIgnored public var showCopied: ((any RemoteFileSystem, String) -> Void)?
    public nonisolated static let showEvery: Duration = .seconds(2)
    /// Con qué nombre se guarda aquí cada trozo de la ruta y cómo se busca uno libre (los de `TransferRun`; Windows pone
    /// los suyos: hay caracteres que no admite).
    @ObservationIgnored public var localName: @Sendable (String) -> String? = { RemotePath.isValidName($0) ? $0 : nil }
    @ObservationIgnored public var freeName: @Sendable (URL) -> URL = TransferRun.freeName

    public init() {}

    public var active: Int { jobs.filter { !$0.finished }.count }

    public func clearFinished() { jobs.removeAll { $0.finished } }

    /// Entre dos servidores (o el mismo, o el panel local y un servidor): lectura y escritura a la vez, en memoria; nada
    /// pasa por el disco de este equipo. `names`: con qué nombre va cada uno (`TransferNames.plan`; nil, se salta).
    public func bridge(_ entries: [RemoteEntry], from src: any RemoteFileSystem, to dst: any RemoteFileSystem, dir: String,
                       names: [String: String?] = [:]) {
        let job = TransferJob(title: entries.count == 1 ? entries[0].name : L("\(entries.count) elementos"),
                              from: src.label, to: "\(dst.label):\(dst.shown(dir))")
        let verify = verify()
        let shown = ShowCopied { [weak self] in self?.showCopied?(dst, dir) }   // (aquí: la copia no retiene `self`)
        run(job, destination: (dst, dir)) { job in
            var report = job.report
            report.between = { await shown.tick() }
            try await TransferRun.bridge(entries, from: src, to: dst, dir: dir, names: names, verify: verify, report: report)
        }
    }

    /// Del servidor a una carpeta de este equipo (sin pisar nada: «nombre 2.ext» si ya existe).
    public func download(_ entries: [RemoteEntry], from src: any RemoteFileSystem, to folder: URL) {
        let job = TransferJob(title: entries.count == 1 ? entries[0].name : L("\(entries.count) elementos"),
                              from: src.label, to: AppPaths.tilde(folder.path))
        let verify = verify(), localName = localName, freeName = freeName
        run(job, destination: nil) { job in
            try await TransferRun.download(entries, from: src, to: folder, verify: verify, localName: localName,
                                           freeName: freeName, report: job.report)
        }
    }

    /// De este equipo al servidor (archivos o carpetas enteras).
    public func upload(_ urls: [URL], to dst: any RemoteFileSystem, dir: String) {
        let job = TransferJob(title: urls.count == 1 ? urls[0].lastPathComponent : L("\(urls.count) elementos"),
                              from: LocalFileSystem.thisComputer, to: "\(dst.label):\(dst.shown(dir))")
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
