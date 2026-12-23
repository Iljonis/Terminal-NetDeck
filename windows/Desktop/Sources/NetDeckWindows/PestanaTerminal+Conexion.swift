import Foundation
import NetDeckCore
import SwiftTerm

/// La pestaña, vista por `ConnectionWatch`: la misma conexión que en el Mac (`TerminalSession`).
/// (en su propio archivo: con la conformidad en el de la clase, Swift la haría entera del hilo principal)
@MainActor
extension PestanaTerminal: ConnectionHost {
    var exited: Bool { closed }
    var resyncs: Int { filas.resyncs }
    var offersToSave: Bool { ofreceGuardar() }
    nonisolated var showsTerminal: Bool { explorador == nil || consola }

    var cursorRow: Int { alDia().cursorRow }
    var cursorLine: String { alDia().cursorLine }
    func lines(from row: Int) -> [String] { alDia().text(from: row) }

    /// Las filas del búfer: sólo se lee lo que ha podido cambiar desde la última vez (`BufferRows.refresh`).
    private func alDia() -> BufferRows {
        guard leida != revision else { return filas }
        let t = terminal
        if filas.refresh(top: { Self.leer(t.contentSnapshot(region: .rows(0..<0))) },
                         rows: { Self.leer(t.contentSnapshot(region: $0.map { .rows($0..<Int.max) } ?? .all)) },
                         screen: { Self.leer(t.contentSnapshot(region: .history(maximumScrollbackRows: 0))) }) {
            leida = revision
        }
        return filas
    }

    private static func leer(_ s: TerminalContentSnapshot) -> BufferRows.Read {
        .init(rows: s.rows.map(\.text), first: s.capturedRange.lowerBound, screenTop: s.liveTopRow, cursorRow: s.cursorRow,
              layout: [s.dimensions.cols, s.dimensions.rows, s.bufferKind == .alt ? 1 : 0])
    }

    /// Una macro, un botón, MultiExec o la contraseña: al equipo, sin pasar por el teclado.
    func send(bytes: [UInt8]) {
        guard !closed else { return }
        watch.sending(bytes)
        mandar(bytes)
    }

    func restart() {
        gate.abortAll()
        guard iniciada else { return conectar() }
        cortar(watch.retiring())
        watch.restarting()
        arrancar()
    }

    func enter(_ hop: ConnectionRoute) {
        route = hop
        arrancar()
    }

    func cancelPasswordContext() { watch.cancelCommand() }
    func typedHop() -> ConnectionRoute? { porElSalto?() }
    func ask(_ question: ConnectionQuestion) async -> Bool { await alPreguntar?(question) ?? false }
    func passwordChanged(_ event: PasswordAutomation.Event) { alSuceso?(event) }
    func entered(with password: TypedPassword.Candidate) { alEntrar?(password) }

    private func arrancar() {
        iniciada = true
        watch.launching()
        if let problema = route.launchProblem() { return falla(problema) }     // (el puerto serie, su trama o el programa)
        do { try lanzar() } catch { return falla(error.localizedDescription) }
        watch.launched()
        guard route.transport == .serial, let linea = route.serial else { return }
        say("\u{1b}[38;5;51m[NetDeck] " + L("\(linea.device) a \(String(linea.speed)) \(linea.frame) · para salir, cierra la pestaña")
            + "\u{1b}[0m\r\n")
    }

    /// No arranca: el motivo en la pestaña (Intro reintenta) y, si es la consola serie, también como aviso.
    private func falla(_ problema: String) {
        noArranca()
        ErrorLog.error("pestaña", "«\(title)» no arranca: \(problema)")
        watch.failed(problema)
        if route.transport == .serial { alFallar?(L("✗ «\(title)»: \(problema)")) }
    }
}

/// Lo que le pide la ventana, siempre en el hilo de WinUI (que es el principal).
extension PestanaTerminal {
    /// La primera vez: al abrir la pestaña o, si es de explorador, al pedir su consola.
    func conectar() { MainActor.assumeIsolated { arrancar() } }

    /// Otra conexión en la misma pestaña (el historial se queda).
    func reconectar() { MainActor.assumeIsolated { restart() } }

    /// Lo que teclea o pega el usuario y sí llega al equipo.
    func teclear(_ bytes: [UInt8]) {
        guard !closed else { return }
        MainActor.assumeIsolated { watch.typing(bytes) }
        mandar(bytes)
    }

    /// La ✕ del aviso (`dismissPasswordNotice` del Mac): se deja de esperar la contraseña, sin parar macros.
    func descartar() {
        MainActor.assumeIsolated { cancelPasswordContext() }
        avisoClave = nil
    }

    /// Corta lo que esté escribiendo la app en ella.
    func cancelar() {
        MainActor.assumeIsolated { gate.abortAll() }
        descartar()
    }

    func cambiarModo(_ modo: PasswordAutomation.Mode) {
        MainActor.assumeIsolated {
            guard modo != passwords.mode else { return }
            cancelPasswordContext()
            passwords.mode = modo
        }
    }
}
