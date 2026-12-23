import Foundation
import Observation

/// Lo que pasa en la hoja «Buscar en los registros», igual en las dos apps: la consulta con sus opciones, los aciertos, el
/// elegido y su contexto. La búsqueda es `LogSearch`; cada app sólo pinta. Se hace uno cada vez que se abre la hoja.
@MainActor @Observable
public final class LogFinder {
    public enum Tone: Sendable { case quiet, warning, failure }

    public let folder: URL
    public var query = ""
    // (cambiar una opción repite la búsqueda ya hecha)
    public var isRegex = false { didSet { rerun(isRegex != oldValue) } }
    public var caseSensitive = false { didSet { rerun(caseSensitive != oldValue) } }
    public var wholeWord = false { didSet { rerun(wholeWord != oldValue) } }
    /// «»: todos los equipos.
    public var host = "" { didSet { rerun(host != oldValue) } }
    public var period = LogPeriod.all { didSet { rerun(period != oldValue) } }
    public var selected: LogHit.ID? { didSet { if selected != oldValue { loadContext() } } }
    public private(set) var hosts: [String] = []
    public private(set) var result: LogSearchResult?
    public private(set) var matcher: LogMatcher?
    public private(set) var failure: String?
    public private(set) var context: [LogContextLine] = []
    public private(set) var searching = false
    /// Hay aciertos nuevos: el foco pasa a la lista.
    @ObservationIgnored public var onHits: () -> Void = {}
    @ObservationIgnored private var turn = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var contextTask: Task<Void, Never>?

    public init(folder: URL) { self.folder = folder }

    public var hits: [LogHit] { result?.hits ?? [] }
    public var current: LogHit? { hits.first { $0.id == selected } }

    public var hostOptions: FormOptions<String> { [("", L("Todos los equipos"))] + hosts.map { ($0, $0) } }
    public static var periodOptions: FormOptions<LogPeriod> { LogPeriod.allCases.map { ($0, $0.title) } }

    /// «N líneas en M archivos», el tope, lo que no se ha leído y el reparto por equipo; o el error del regex.
    public var status: [(text: String, tone: Tone)] {
        if let failure { return [(failure, .failure)] }
        guard let result else { return [(L("Se busca en \(AppPaths.tilde(folder.path))"), .quiet)] }
        let summary = ([result.summary] + result.warnings).joined(separator: " · ")
        return [(summary, result.warnings.isEmpty ? .quiet : .warning)] + (result.hostSummary().map { [($0, .quiet)] } ?? [])
    }

    public func loadHosts() async {
        let folder = folder
        hosts = await Task.detached { LogSearch.hosts(in: folder) }.value
    }

    public func search() {
        let q = LogQuery(text: query, isRegex: isRegex, caseSensitive: caseSensitive, wholeWord: wholeWord,
                         host: host.isEmpty ? nil : host, period: period)
        guard !q.trimmed.isEmpty else { return }
        task?.cancel()
        turn += 1
        let mine = turn, folder = folder
        searching = true
        failure = nil
        task = Task.detached { [weak self] in
            let outcome = Result { try LogSearch.search(q, in: folder, isCancelled: { Task.isCancelled }) }
            let compiled = try? q.matcher()
            await self?.finish(outcome, compiled, turn: mine)
        }
    }

    /// Al cerrar la hoja: lo que quede a medias ya no hace falta.
    public func stop() {
        turn += 1
        searching = false
        task?.cancel()
        contextTask?.cancel()
    }

    /// Las flechas en la lista, donde no la lleva el sistema.
    public func move(_ step: Int) {
        guard !hits.isEmpty else { return }
        let now = hits.firstIndex { $0.id == selected }
        selected = hits[now.map { min(max($0 + step, 0), hits.count - 1) } ?? 0].id
    }

    private func rerun(_ changed: Bool) { if changed, result != nil || failure != nil { search() } }

    private func finish(_ outcome: Result<LogSearchResult, any Error>, _ compiled: LogMatcher?, turn mine: Int) {
        guard mine == turn else { return }                          // (otra búsqueda más reciente: ésta ya no vale)
        searching = false
        switch outcome {
        case .success(let found):
            (result, matcher) = (found, compiled)
            selected = found.hits.first?.id
            loadContext()                                           // (el mismo acierto con otra consulta: `selected` no cambia)
            if !found.hits.isEmpty { onHits() }
        case .failure(let error):
            (result, selected, context) = (nil, nil, [])
            failure = error.localizedDescription
        }
    }

    private func loadContext() {
        contextTask?.cancel()
        guard let hit = current else { context = []; return }
        // (fuera del hilo principal y por trozos: un registro grande o comprimido no congela la ventana)
        contextTask = Task.detached { [weak self] in
            let lines = LogSearch.context(file: hit.file, line: hit.line, isCancelled: { Task.isCancelled })
            await self?.show(lines, of: hit.id)
        }
    }

    /// Una lectura cancelada puede acabar después que la buena, y a medias: no cuenta.
    private func show(_ lines: [LogContextLine], of id: LogHit.ID) { if !Task.isCancelled, selected == id { context = lines } }
}

extension LogHit {
    /// «día · archivo:línea», debajo de cada acierto.
    public var place: String { "\(file.deletingLastPathComponent().lastPathComponent) · \(file.lastPathComponent):\(line)" }
}
