import AppKit
import Darwin
import NetDeckCore
import Observation
import SwiftTerm

/// Salidas del equipo: lo sube la cola de salida, lo lee el principal.
nonisolated final class OutputCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    private var scheduled = false

    var value: Int { lock.withLock { n } }

    /// true si hay que avisar al hilo principal (uno por tanda).
    func bump() -> Bool {
        lock.withLock {
            n += 1
            defer { scheduled = true }
            return !scheduled
        }
    }

    func delivered() { lock.withLock { scheduled = false } }
}

/// Proceso (o canal SSH) → registro → resaltado (tipo ChromaTerm) → terminal, en su propia cola: una salida enorme no
/// frena la interfaz. (`nonisolated`: `LocalProcess` llama al delegado desde su cola; con el principal por defecto
/// sería una conformidad aislada y la llamada fuera del principal fallaría al ejecutarse.)
nonisolated final class OutputPipe: LocalProcessDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "netdeck.salida", qos: .userInteractive)
    let highlighter = Highlighter()
    let counter = OutputCounter()
    nonisolated(unsafe) weak var view: TerminalView?
    var onOutput: @Sendable () -> Void = {}
    /// (generación del proceso, código de salida)
    var onExit: @Sendable (Int, Int32?) -> Void = { _, _ in }
    /// Lo que sale, tal cual (para el registro de la sesión); en la cola de salida.
    var sink: (@Sendable (ArraySlice<UInt8>) -> Void)?
    /// Cada arranque (reconectar) es una generación: lo que llegue de un proceso anterior se ignora.
    private let lock = NSLock()
    private var generation = 0
    private var size = winsize(ws_row: 24, ws_col: 80, ws_xpixel: 0, ws_ypixel: 0)

    func next() -> Int { lock.withLock { generation += 1; return generation } }
    var current: Int { lock.withLock { generation } }

    func receive(_ slice: ArraySlice<UInt8>) {
        sink?(slice)
        let out = highlighter.process(slice)
        view?.feed(byteArray: out[...])
        if counter.bump() { onOutput() }
    }

    /// Texto propio de la app (avisos «[NetDeck] …»): sin resaltar ni registrar.
    func say(_ text: String) {
        queue.async { [weak self] in
            self?.view?.feed(text: text)
            if self?.counter.bump() == true { self?.onOutput() }
        }
    }

    func dataReceived(slice: ArraySlice<UInt8>) { receive(slice) }

    func processTerminated(_ source: LocalProcess, exitCode: Int32?) { onExit(current, exitCode) }

    func getWindowSize() -> winsize { lock.withLock { size } }

    func setSize(cols: Int, rows: Int) {
        lock.withLock { size = winsize(ws_row: UInt16(rows), ws_col: UInt16(cols), ws_xpixel: 0, ws_ypixel: 0) }
    }

    /// Reglas, colores y si está activo (se aplican en la cola de salida, entre trozo y trozo).
    func configure(rules: [HighlightRule], palette: [String: RGB], enabled: Bool) {
        queue.async { [highlighter] in
            highlighter.rules = rules
            highlighter.palette = palette
            highlighter.enabled = enabled
        }
    }
}

/// La vista de SwiftTerm de una pestaña.
final class NetDeckTerminalView: TerminalView {
    /// ⌘F: la barra de búsqueda de SwiftTerm.
    func showFind() {
        let item = NSMenuItem()
        item.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        performFindPanelAction(item)
    }

    // Selección rectangular: ⌥ + arrastrar (como SecureCRT o iTerm), sólo las columnas del rectángulo de cada fila.
    // SwiftTerm no la tiene: se dibuja encima y el texto sale de la pantalla (`BlockSelection`). Si el programa del
    // equipo sigue al ratón, ⌥ + arrastrar es suyo.

    /// El rectángulo (filas y columnas de pantalla) y su texto: lo que copia ⌘C mientras esté.
    private(set) var block: BlockSelection?
    private(set) var blockText: String?
    private var blockAnchor: (row: Int, col: Int)?
    private var blockDragged = false
    private var blockDimensions = (cols: 80, rows: 24)
    private lazy var blockOverlay: BlockOverlay = {
        let v = BlockOverlay(frame: .zero)
        addSubview(v, positioned: .above, relativeTo: nil)
        return v
    }()

    private func wantsBlock(_ event: NSEvent) -> Bool {
        event.modifierFlags.contains(.option) && (!allowMouseReporting || currentMouseMode == .off)
    }

    /// El tamaño de la celda, como lo calcula SwiftTerm (`TerminalFont.cell`: la «W» por carácter, también en las CJK).
    var cellSize: CGSize {
        TerminalFont.cell(font, lineSpacing: lineSpacing, scale: window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1)
    }

    /// La celda de pantalla (fila desde arriba, columna) bajo un punto de la vista.
    func cell(at p: CGPoint) -> (row: Int, col: Int) {
        let c = cellSize
        return (min(max(0, Int((bounds.height - p.y) / c.height)), blockDimensions.rows - 1),
                min(max(0, Int(p.x / c.width)), blockDimensions.cols - 1))
    }

    /// El centro de una celda de pantalla, en puntos de la vista (capturas y pruebas).
    func point(ofCell row: Int, _ col: Int) -> CGPoint {
        let c = cellSize
        return CGPoint(x: (CGFloat(col) + 0.5) * c.width, y: bounds.height - (CGFloat(row) + 0.5) * c.height)
    }

    private func showBlock(_ b: BlockSelection) {
        block = b
        let c = cellSize
        blockOverlay.color = selectedTextBackgroundColor
        blockOverlay.frame = NSRect(x: CGFloat(b.cols.lowerBound) * c.width,
                                    y: bounds.height - CGFloat(b.rows.upperBound + 1) * c.height,
                                    width: CGFloat(b.cols.count) * c.width, height: CGFloat(b.rows.count) * c.height)
        blockOverlay.isHidden = false
    }

    /// Quita el rectángulo (al hacer clic, teclear o moverse la pantalla: deja de corresponder a lo que se ve).
    func clearBlock() {
        guard block != nil || blockAnchor != nil else { return }
        block = nil
        blockText = nil
        blockAnchor = nil
        blockOverlay.isHidden = true
    }

    /// El texto del rectángulo con lo que hay ahora en pantalla.
    func blockContents(_ b: BlockSelection) -> String {
        let snap = terminalStateSnapshot()
        var screen = Array(repeating: (text: "", cellWidths: [Int]()), count: snap.dimensions.rows)
        for r in snap.visibleRows where screen.indices.contains(r.row) { screen[r.row] = (r.text, r.cellWidths) }
        return b.text(of: screen)
    }

    /// Lo elegido con el doble clic (`WordSelection`), para seguir por palabras al arrastrar.
    private var word: WordSelection.Span?
    /// Si llega al borde derecho: lo que copia SwiftTerm y la última celda, que enseña como elegida pero no copia.
    private var cut: (copied: String, last: Character)?
    private var cutText: String? {
        guard let cut, selectionActive, getSelection() ?? "" == cut.copied else { return nil }
        return cut.copied + String(cut.last)
    }

    /// La palabra bajo el puntero, con los separadores de Ajustes; nil si vale lo que ha elegido SwiftTerm (`chosen`).
    private func word(under event: NSEvent, chosen: String = "") -> WordSelection.Span? {
        let snap = terminalStateSnapshot()
        blockDimensions = (max(1, snap.dimensions.cols), max(1, snap.dimensions.rows))
        let at = cell(at: convert(event.locationInWindow, from: nil))
        let line = snap.visibleRows.first { $0.row == at.row }
        let row = snap.viewportRow + at.row
        return WordSelection.columns(
            at: at.col, in: (line?.text ?? "", line?.cellWidths ?? []), cols: blockDimensions.cols,
            separators: UserDefaults.standard.string(forKey: WordSelection.key) ?? WordSelection.defaultSeparators, chosen: chosen
        ).map { ((row, $0.lowerBound), (row, $0.upperBound)) }
    }

    private func select(_ span: WordSelection.Span) {
        setSelectionRange(start: Position(col: span.from.col, row: span.from.row), end: Position(col: span.to.col, row: span.to.row))
        let snap = terminalStateSnapshot(), end = span.from < span.to ? span.to : span.from
        cut = nil
        guard end.col == snap.dimensions.cols, let line = snap.visibleRows.first(where: { $0.row == end.row - snap.viewportRow }),
              line.cellWidths.reduce(0, +) == end.col, line.cellWidths.last == 1, let last = line.text.last, !last.isWhitespace else { return }
        cut = (getSelection() ?? "", last)
    }

    override func mouseDown(with event: NSEvent) {
        let before = selectionActive ? word : nil
        (word, cut) = (nil, nil)
        guard wantsBlock(event) else {
            clearBlock()
            super.mouseDown(with: event)
            // (⇧ + clic tras un doble clic: sigue por palabras)
            if event.clickCount == 1, event.modifierFlags.contains(.shift), let before, let other = word(under: event) {
                word = before
                return select(WordSelection.extend(before, to: other))
            }
            // (si el programa del equipo sigue al ratón, el clic es suyo; con ⇧, del terminal)
            guard event.clickCount == 2,
                  !allowMouseReporting || currentMouseMode == .off || event.modifierFlags.contains(.shift) else { return }
            word = word(under: event, chosen: getSelection() ?? "")
            word.map(select)
            return
        }
        clearBlock()
        selectNone()
        window?.makeFirstResponder(self)
        let d = terminalStateSnapshot().dimensions
        blockDimensions = (max(1, d.cols), max(1, d.rows))
        blockAnchor = cell(at: convert(event.locationInWindow, from: nil))
        blockDragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let a = blockAnchor else {
            super.mouseDragged(with: event)
            if let word, let other = self.word(under: event) { select(WordSelection.extend(word, to: other)) }
            return
        }
        blockDragged = true
        showBlock(BlockSelection(from: a, to: cell(at: convert(event.locationInWindow, from: nil))))
    }

    // Ratón tipo PuTTY/SecureCRT (Ajustes → Terminal → Ratón; los dos apagados de serie).

    /// Copiar al seleccionar: al soltar el botón, lo seleccionado (si hay algo) va al portapapeles.
    override func mouseUp(with event: NSEvent) {
        if let a = blockAnchor {
            blockAnchor = nil
            guard blockDragged else { clearBlock(); return }          // (⌥ + clic sin arrastrar: nada)
            let b = BlockSelection(from: a, to: cell(at: convert(event.locationInWindow, from: nil)))
            showBlock(b)
            blockText = blockContents(b)
            if UserDefaults.standard.bool(forKey: AppSettings.copyOnSelectKey), let t = blockText, !t.isEmpty {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(t, forType: .string)
            }
            return
        }
        super.mouseUp(with: event)
        // (fuera de la ventana, SwiftTerm sigue desplazando y eligiendo solo, y por letras)
        if let word, let other = self.word(under: event) { select(WordSelection.extend(word, to: other)) }
        guard UserDefaults.standard.bool(forKey: AppSettings.copyOnSelectKey), selectionActive,
              let text = cutText ?? getSelection(), !text.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// ⌘C: el rectángulo si lo hay, las palabras hasta el borde o la selección de siempre.
    override func copy(_ sender: Any) {
        guard let t = blockText ?? cutText, !t.isEmpty else { super.copy(sender); return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(t, forType: .string)
    }

    override func setFrameSize(_ newSize: NSSize) {
        if newSize != frame.size { clearBlock() }
        super.setFrameSize(newSize)
    }

    /// Antes de pegar (⌘V, «Pegar», clic derecho): la app mira si hay que revisarlo (`AppModel.reviewPaste`). true = lo
    /// atiende ella con la ventana de revisión; false, se pega como siempre.
    var onPaste: ((String) -> Bool)?

    override func paste(_ sender: Any) {
        if let text = NSPasteboard.general.string(forType: .string), onPaste?(text) == true { return }
        markingPaste { super.paste(sender) }
    }

    /// Lo revisado y aceptado, entero y de golpe por el mismo camino que ⌘V (entre corchetes si el equipo lo pide). Si el
    /// portapapeles ha cambiado desde la revisión, va lo revisado, no lo nuevo.
    func pasteReviewed(_ text: String, changeCount: Int) {
        let pb = NSPasteboard.general
        markingPaste {
            if pb.changeCount == changeCount, pb.string(forType: .string) == text { super.paste(self) } else { pasteText(text) }
        }
    }

    /// Lo que llega ahora al delegado viene de un pegado (`AppModel.userInput`: su Intro no pregunta en MultiExec).
    /// SwiftTerm se lo pasa en una vuelta posterior del hilo principal (`DispatchQueue.main.async`), así que la marca se
    /// quita en la siguiente.
    var pasting: Bool { pastes > 0 }
    private var pastes = 0

    private func markingPaste(_ paste: () -> Void) {
        pastes += 1
        paste()
        DispatchQueue.main.async { [weak self] in self?.pastes -= 1 }
    }

    /// Pegar con clic derecho: por `paste(_:)`, el mismo camino que ⌘V (pegado entre corchetes y lo que haga la app
    /// con lo tecleado: MultiExec, Esc…). Con ⌃/⌥, o si el programa del equipo sigue al ratón, como siempre.
    override func rightMouseDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection([.control, .option])
        guard UserDefaults.standard.bool(forKey: AppSettings.pasteOnRightClickKey), mods.isEmpty,
              !allowMouseReporting || currentMouseMode == .off else {
            super.rightMouseDown(with: event)
            return
        }
        window?.makeFirstResponder(self)
        paste(self)
    }

    /// El menú del clic derecho (o ⌃/⌥+clic derecho con «Pegar con clic derecho»).
    override func menu(for event: NSEvent) -> NSMenu? {
        let m = NSMenu()
        m.autoenablesItems = false
        func item(_ title: String, _ action: Selector, _ key: String, enabled: Bool = true) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self
            i.isEnabled = enabled
            m.addItem(i)
        }
        item(L("Copiar"), #selector(copy(_:)), "c", enabled: selectionActive || blockText?.isEmpty == false)
        item(L("Pegar"), #selector(paste(_:)), "v", enabled: NSPasteboard.general.string(forType: .string) != nil)
        m.addItem(.separator())
        item(L("Seleccionar todo"), #selector(selectAll(_:)), "a")
        item(L("Buscar en la salida…"), #selector(findFromMenu), "f")
        return m
    }

    @objc private func findFromMenu() { showFind() }

    override func rightMouseUp(with event: NSEvent) {
        if UserDefaults.standard.bool(forKey: AppSettings.pasteOnRightClickKey),
           event.modifierFlags.intersection([.control, .option]).isEmpty,
           !allowMouseReporting || currentMouseMode == .off { return }
        super.rightMouseUp(with: event)
    }
}

/// El rectángulo de la selección con ⌥: el color de la selección, translúcido, encima del texto (no recibe clics).
final class BlockOverlay: NSView {
    var color = NSColor.selectedTextBackgroundColor { didSet { needsDisplay = true } }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        color.withAlphaComponent(0.45).setFill()
        bounds.fill()
        color.setStroke()
        NSBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5)).stroke()
    }
}

/// Una pestaña: proceso (ssh/telnet o la shell local) + vista + resaltado + automatización de contraseña. Es el `TerminalIO` del núcleo.
@MainActor @Observable
final class TerminalSession: Identifiable, ConnectionHost, TerminalViewDelegate {
    enum State: Equatable { case connecting, connected, exited(Int32?) }

    @ObservationIgnored let id = UUID()
    /// Cambia si hay que pasar a «ssh en el salto» (el salto no deja reenviar).
    @ObservationIgnored private(set) var route: ConnectionRoute
    @ObservationIgnored let view: NetDeckTerminalView
    @ObservationIgnored let gate = AutomationGate()
    @ObservationIgnored let passwords: PasswordAutomation
    @ObservationIgnored let ledger: CredentialLedger
    var title: String
    var state = State.connecting
    /// Ha salido algo mientras no se veía (•).
    var activity = false
    /// El equipo en el que se está y el nombre de la pestaña.
    var place = TabPlace()
    var device: String? { place.device }
    var tabTitle: String { place.title(route) }
    var customTitle: String? { place.customTitle }
    var pathDescription: String { place.path(route) }

    func rename(_ name: String?) {
        place.rename(name)
        DebugLog.log("pestaña", "«\(title)» renombrada: \(customTitle.map { "«\($0)»" } ?? "nombre del equipo")")
    }
    var exited: Bool { if case .exited = state { true } else { false } }
    /// Grabando a un archivo (● REC).
    private(set) var logFile: URL?
    @ObservationIgnored private var logger: SessionLogger?
    /// Se ve ahora (pestaña elegida o panel de la vista).
    @ObservationIgnored var isVisible = false
    @ObservationIgnored var loggedIn = false { didSet { if loggedIn { state = .connected } } }
    /// El perfil de su sesión (`TerminalProfile`; lo aplica `AppModel.applyProfile`) y lo que ha quedado de él:
    /// el tema (también para los colores del resaltado) y el prompt propio («# @prompt …»; nil = el genérico).
    @ObservationIgnored var profile = TerminalProfile()
    @ObservationIgnored private(set) var theme: Theme?
    @ObservationIgnored var promptRule: PromptRule?
    @ObservationIgnored private var appliedScrollback = TerminalHistory.current
    /// Los puntos de ⌘+ / ⌘- de esta pestaña sobre su tamaño (0 = el de siempre; no se guarda).
    @ObservationIgnored var fontZoom = 0
    @ObservationIgnored var onEvent: ((TerminalSession, PasswordAutomation.Event) -> Void)?
    /// La que has escrito tú en un «Password:» y ha entrado (para ofrecer guardarla en el Llavero).
    @ObservationIgnored var onTypedPassword: ((TerminalSession, TypedPassword.Candidate) -> Void)?
    @ObservationIgnored var offerTypedPassword: () -> Bool = { false }
    /// Lo que teclea el usuario (Esc, MultiExec, Intro…): true = ya está atendido, no se envía aquí.
    @ObservationIgnored var onInput: ((TerminalSession, [UInt8]) -> Bool)?
    /// Sesión cerrada: Intro = reconectar, Esc = cerrar la pestaña.
    @ObservationIgnored var onReconnect: ((TerminalSession) -> Void)?
    @ObservationIgnored var onCloseRequest: ((TerminalSession) -> Void)?
    /// «administratively prohibited» con -J: el modelo da otra ruta (ssh escrito en el salto) o nil.
    @ObservationIgnored var onForwardingRefused: ((TerminalSession) -> ConnectionRoute?)?
    /// Lo que pregunta su conexión (la clave del equipo ha cambiado, entrar por el salto a mano).
    @ObservationIgnored var onQuestion: ((TerminalSession, ConnectionQuestion) async -> Bool)?
    /// El registro no se puede crear o ha dejado de escribirse (el aviso, ya escrito).
    @ObservationIgnored var onLogFailed: ((TerminalSession, String) -> Void)?
    /// La consola serie no se abre (ruta, trama o un valor que el puerto no acepta): el aviso «✗ …», ya escrito.
    @ObservationIgnored var onProblem: ((TerminalSession, String) -> Void)?
    /// El contenedor que la muestra ahora (pestaña o panel de la vista dividida).
    @ObservationIgnored weak var host: NSView?
    /// SFTP/FTP: el explorador de archivos (lo que se ve por defecto); la consola sftp, sólo si se pide.
    @ObservationIgnored var browser: RemoteBrowser?
    /// El explorador SFTP al lado del terminal (pestañas ssh); nil hasta que se abre la primera vez.
    var sidePanel: SFTPSidePanel?
    /// SFTP/FTP: el panel local (las carpetas del Mac, a la izquierda del explorador); nil hasta que se ve.
    var localBrowser: RemoteBrowser?
    /// Con explorador: se ve la consola en vez de la vista gráfica.
    var showConsole = false
    var showsTerminal: Bool { browser == nil || showConsole }
    @ObservationIgnored var anywayConfirmed = false
    @ObservationIgnored var askedToSave = false
    /// La consola ya ha arrancado (en SFTP espera a que se pida; así no se conecta dos veces).
    @ObservationIgnored private(set) var started = false
    @ObservationIgnored var deferredEnvironment: [String: String] = [:]
    /// El askpass con los Ajustes de ahora (contraseña automática, credencial por defecto, ssh_config), en cada
    /// conexión: al reconectar, tras aceptar una clave nueva o al entrar por el salto a mano, no el de cuando se abrió.
    @ObservationIgnored var askpassEnvironment: (@MainActor () -> [String: String])?

    @ObservationIgnored let pipe = OutputPipe()
    @ObservationIgnored private var process: LocalProcess?
    /// Consola serie: el puerto abierto por la app (sin proceso).
    @ObservationIgnored private var serialPort: SerialPort?
    @ObservationIgnored private var environment: [String: String] = [:]
    /// Las filas del búfer, leídas por partes y con filas absolutas que no retroceden (`BufferRows`).
    @ObservationIgnored private var bufferRows = BufferRows()
    /// La revisión de la salida de la última lectura (sin salida nueva, no se vuelve a leer).
    @ObservationIgnored private var readRevision: Int?
    /// Todo lo que pasa en su conexión, igual que en Windows.
    @ObservationIgnored private lazy var watch = ConnectionWatch(self) { AppSettings.sshConfigFile }

    init(route: ConnectionRoute, passwords: PasswordAutomation, ledger: CredentialLedger) {
        self.route = route
        self.passwords = passwords
        self.ledger = ledger
        self.title = route.title
        view = NetDeckTerminalView(frame: NSRect(x: 0, y: 0, width: 800, height: 500))
        view.optionAsMetaKey = false                   // (⌥ para «@», «#», «|» en teclado español)
        view.changeScrollback(TerminalHistory.current) // (Ajustes → Terminal; SwiftTerm guarda 500)
        view.terminalDelegate = self
        pipe.view = view
        passwords.onRetry = { [weak self] in self?.watch.outputArrived() }
        let counter = pipe.counter
        pipe.onOutput = { [weak self] in
            Task { @MainActor [weak self] in
                counter.delivered()
                guard let self else { return }
                if !isVisible, !activity { activity = true }
                watch.outputArrived()
            }
        }
        pipe.onExit = { [weak self] gen, code in
            Task { @MainActor in self?.processExited(generation: gen, code: code) }
        }
    }

    /// `extraEnvironment`: el askpass (contraseña de sesión automática).
    func start(extraEnvironment: [String: String] = [:]) {
        environment = extraEnvironment
        started = true
        launch()
    }

    /// La consola de una pestaña con explorador, la primera vez que se pide.
    func startIfNeeded() {
        if !started { start(extraEnvironment: deferredEnvironment) }
    }

    private func launch() {
        watch.launching()
        if let problem = route.launchProblem() { return fail(problem) }  // (el adaptador serie, su trama o el programa)
        if route.transport == .serial { return openSerial() }
        var (exe, args) = route.command(sharing: AppSettings.jumpSharing, configFile: AppSettings.sshConfigFile)
        // (sftp es ssh por debajo: tampoco le llega el idioma del Mac)
        var env = TerminalEnvironment.prepare(ProcessInfo.processInfo.environment, forSSH: exe == "/usr/bin/ssh" || exe == "/usr/bin/sftp",
                                              sendLocale: UserDefaults.standard.bool(forKey: AppSettings.sendLocaleKey))
        env[Askpass.flag] = nil
        if let fresh = askpassEnvironment { environment = fresh() }
        env.merge(environment) { $1 }
        // (capturas de desarrollo: la terminal local, sin el prompt de este Mac. Una shell de login lee /etc/profile, que
        // pone tu usuario y el nombre del equipo; NETDECK_HOME no cambia el HOME de lo que se lanza. Sin login, sin
        // perfiles, con un prompt de ejemplo y la carpeta de ejemplo)
        if ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT"] != nil, route.isLocal {
            (exe, args) = ("/bin/sh", [])
            env["HOME"] = AppPaths.home.path
            env["PS1"] = "tu.usuario@mac:~$ "
            for k in ["ENV", "BASH_ENV", "PROMPT_COMMAND", "ZDOTDIR"] { env[k] = nil }
        }
        let d = view.terminalDimensions
        pipe.setSize(cols: d.cols, rows: d.rows)
        let gen = pipe.next()
        let p = LocalProcess(delegate: pipe, dispatchQueue: pipe.queue)
        process = p
        state = .connecting
        watch.launched()
        p.startProcess(executable: exe, args: args, environment: env.map { "\($0.key)=\($0.value)" },
                       // (la local y la consola sftp, en tu carpeta: la de la app es «/» y `get` no puede escribir ahí)
                       currentDirectory: route.isLocal || SFTPPanel.offersConsole(route) ? AppPaths.home.path : nil)
        DebugLog.log("pestaña", "«\(title)» #\(gen) arranca: \(exe) \(args.joined(separator: " "))"
                     + (route.thenCommand.map { " · luego en el salto: «\($0)»" } ?? "")
                     + (p.running ? "" : " · NO ARRANCA"))
        if !p.running { ErrorLog.error("pestaña", "«\(title)» no arranca: \(exe)") }
    }

    /// No arranca: el motivo en la pestaña (Intro reintenta) y, si es la consola serie, también como aviso.
    private func fail(_ problem: String) {
        _ = pipe.next()
        state = .exited(nil)
        ErrorLog.error("pestaña", "«\(title)» no arranca: \(problem)")
        watch.failed(problem)
        if route.transport == .serial { onProblem?(self, L("✗ «\(title)»: \(problem)")) }
    }

    /// Consola serie: la app abre el puerto y le aplica la trama, comprobada (`SerialPort`); si el puerto se cierra
    /// solo (adaptador desenchufado), como una sesión cerrada: Intro reabre, Esc cierra la pestaña.
    private func openSerial() {
        let line = route.serial ?? SerialLine()          // (sin puerto, `SerialPort` lo rechaza con su motivo)
        serialPort?.close()
        serialPort = nil
        let pipe = pipe
        let gen = pipe.next()
        do {
            serialPort = try SerialPort(line, queue: pipe.queue, onData: { pipe.receive($0) }, onClose: { why in
                guard gen == pipe.current else { return }
                pipe.say("\r\n\u{1b}[38;5;204m[NetDeck] \(why)\u{1b}[0m")
                pipe.onExit(gen, nil)
            })
        } catch {
            return fail(error.localizedDescription)
        }
        state = .connecting
        watch.launched()
        DebugLog.log("pestaña", "«\(title)» #\(gen) abre el puerto serie \(line.annotation)")
        pipe.say("\u{1b}[38;5;51m[NetDeck] " + L("\(line.device) a \(String(line.speed)) \(line.frame) · para salir, cierra la pestaña")
                 + "\u{1b}[0m\r\n")
    }

    /// Empieza a grabar la salida (texto limpio) en `directory`/AAAA-MM-DD/.
    func startLog(in directory: URL) {
        guard logger == nil else { return }
        let host = route.target.description
        let l: SessionLogger
        do { l = try SessionLogger(directory: directory, name: route.sessionName ?? title, host: host) } catch {
            ErrorLog.error("registro", "«\(title)»: no se puede escribir en \(directory.path): \(error.localizedDescription)")
            onLogFailed?(self, L("✗ No se graba «\(title)»: no se puede escribir en \(AppPaths.tilde(directory.path)) (\(error.localizedDescription))"))
            return
        }
        l.onFailure = { [weak self, weak l] why in
            Task { @MainActor in if let l { self?.logFailed(l, why) } }
        }
        logger = l
        logFile = l.url
        pipe.queue.async { [pipe] in pipe.sink = { l.feed($0) } }
        DebugLog.log("registro", "«\(title)» → \(l.url.path)")
    }

    /// No se ha podido escribir en el registro: se deja de grabar (fuera el ● REC) y se avisa.
    private func logFailed(_ l: SessionLogger, _ why: String) {
        guard logger === l else { return }
        stopLog()
        onLogFailed?(self, L("✗ Se ha dejado de grabar «\(title)»: \(why)"))
    }

    func stopLog() {
        guard let l = logger else { return }
        logger = nil
        logFile = nil
        pipe.queue.async { [pipe] in
            pipe.sink = nil
            l.close()
        }
    }

    /// Reconectar en la misma pestaña (el historial se queda).
    func restart() {
        gate.abortAll()
        guard started else { return startIfNeeded() }
        retireAuthentication()
        if !exited { process?.terminate() }
        serialPort?.close()
        watch.restarting()
        launch()
    }

    func terminate() {
        retireAuthentication()
        gate.abortAll()
        watch.stop()
        browser?.shutdown()
        localBrowser?.shutdown()
        sidePanel?.close()
        process?.terminate()
        serialPort?.close()
        stopLog()
    }

    /// No basta con solicitar SIGTERM: una autenticación enviada mantiene su reserva hasta que el proceso muera. Si a
    /// los 3 s sigue vivo, SIGKILL (como los túneles) y, como mucho 2 s después, se suelta igual: la espera no es eterna.
    private func retireAuthentication() {
        guard let cleanup = watch.retiring() else { return }
        let p = process, pid = p?.shellPid ?? 0, title = title
        guard let p, pid > 0 else { cleanup(); return }
        Task { [weak p] in                                   // (sin la pestaña: al soltarla, SwiftTerm hace lo suyo)
            // (vivo mientras SwiftTerm no lo recoja, que deja su shellPid a 0; si ya no está el proceso, por el PID. La
            // señal, sólo a su hijo sin recoger: nunca a un PID reciclado; sin el proceso, ya lo mata SwiftTerm al soltarlo)
            await ProcessExit.wait(alive: { p.map { $0.shellPid == pid } ?? (kill(pid, 0) == 0 || errno == EPERM) }, kill: {
                guard p?.shellPid == pid else { return }
                DebugLog.log("pestaña", "«\(title)»: el proceso \(pid) no termina con SIGTERM → SIGKILL")
                kill(pid, SIGKILL)
            })
            cleanup()
        }
    }

    private func processExited(generation: Int, code: Int32?) {
        guard generation == pipe.current else { return }      // (un proceso anterior a reconectar)
        state = .exited(code)
        watch.ended(code: code)
    }

    // MARK: - ConnectionHost

    var connection: Int { pipe.current }
    var resyncs: Int { bufferRows.resyncs }
    var offersToSave: Bool { onTypedPassword != nil && offerTypedPassword() }

    func say(_ text: String) { pipe.say(text) }

    func stopProcess() { process?.terminate() }

    func enter(_ hop: ConnectionRoute) {
        route = hop
        launch()
    }

    func typedHop() -> ConnectionRoute? { onForwardingRefused?(self) }

    func ask(_ question: ConnectionQuestion) async -> Bool { await onQuestion?(self, question) ?? false }

    func passwordChanged(_ event: PasswordAutomation.Event) { onEvent?(self, event) }

    func entered(with password: TypedPassword.Candidate) { onTypedPassword?(self, password) }

    func apply(theme t: Theme, font: NSFont) {
        theme = t
        if !view.font.isEqual(font) { view.font = font }     // (SwiftTerm rehace la letra y quita la selección)
        view.nativeBackgroundColor = NSColor(t.background)
        view.nativeForegroundColor = NSColor(t.text)
        view.caretColor = NSColor(t.cursor)
        view.selectedTextBackgroundColor = NSColor(t.selection)
        view.installColors(t.ansi.map { SwiftTerm.Color($0) })
    }

    /// Interlineado (sólo si cambia: SwiftTerm rehace la letra y el tamaño) y suavizado de la letra.
    func apply(lineSpacing: Double, smoothing: Bool) {
        if view.lineSpacing != CGFloat(lineSpacing) { view.lineSpacing = CGFloat(lineSpacing) }
        if view.fontSmoothing != smoothing {
            view.fontSmoothing = smoothing
            view.needsDisplay = true                    // (SwiftTerm sólo lo mira al pintar)
        }
    }

    /// Historial y teclado del perfil (el historial sólo si cambia: SwiftTerm lo rehace).
    func apply(scrollback: Int, optionAsMeta: Bool, backspaceSendsCtrlH: Bool) {
        if scrollback != appliedScrollback {
            view.changeScrollback(scrollback)
            appliedScrollback = scrollback
        }
        view.optionAsMetaKey = optionAsMeta
        view.backspaceSendsControlH = backspaceSendsCtrlH
    }

    func highlight(rules: [HighlightRule], palette: [String: RGB], enabled: Bool) {
        pipe.configure(rules: rules, palette: palette, enabled: enabled)
    }

    func cancelPasswordContext() { watch.cancelCommand() }

    func sendSerialBreak() {
        guard route.transport == .serial, !exited else { return }
        serialPort?.sendBreak()
    }

    // MARK: - TerminalIO (directo al proceso: ni MultiExec ni Esc)

    func send(bytes: [UInt8]) {
        guard !exited else { return }
        watch.sending(bytes)
        process?.send(data: bytes[...])
        serialPort?.write(bytes[...])
    }

    var revision: Int { pipe.counter.value }
    var cursorRow: Int { rows().cursorRow }
    var cursorLine: String { rows().cursorLine }
    func lines(from row: Int) -> [String] { rows().text(from: row) }

    /// Las filas del búfer (historial + pantalla), al día.
    private func rows() -> BufferRows {
        let rev = pipe.counter.value
        // (sólo se da por leída si la lectura ha salido: si no, la siguiente vuelve a intentarlo aunque no llegue salida)
        if readRevision != rev, readBuffer() { readRevision = rev }
        return bufferRows
    }

    /// Sólo lo que ha podido cambiar desde la lectura anterior (`BufferRows.refresh`): la pantalla y lo que ha pasado al
    /// historial, no el historial entero.
    private func readBuffer() -> Bool {
        bufferRows.refresh(top: { Self.read(view.terminalContentSnapshot(region: .rows(0..<0))) },
                           rows: { Self.read(view.terminalContentSnapshot(region: $0.map { .rows($0..<Int.max) } ?? .all)) },
                           screen: { Self.read(view.terminalContentSnapshot(region: .history(maximumScrollbackRows: 0))) })
    }

    /// Las filas como texto, sus números y el tamaño (con la pantalla alternativa: vi, less, tmux).
    private static func read(_ s: TerminalContentSnapshot?) -> BufferRows.Read? {
        s.map { .init(rows: $0.rows.map(\.text), first: $0.capturedRange.lowerBound, screenTop: $0.liveTopRow,
                      cursorRow: $0.cursorRow, layout: [$0.dimensions.cols, $0.dimensions.rows, $0.bufferKind == .alt ? 1 : 0]) }
    }

    // MARK: - TerminalViewDelegate

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        view.clearBlock()
        if exited {
            if data.contains(13) { onReconnect?(self) } else if Array(data) == [27] { onCloseRequest?(self) }
            return
        }
        if onInput?(self, Array(data)) == true {
            // (lo atiende la app: reserva de una automatización, MultiExec o una tecla F de un botón)
            if data.contains(13) { DebugLog.log("autopass", "«\(title)»: Intro atendido por la app (reserva, MultiExec o tecla F)") }
            return
        }
        // (sólo lo que llega al equipo: lo tecleado durante «⏳ Enviando…» no es la contraseña que ha entrado)
        watch.typing(Array(data))
        process?.send(data: data)
        serialPort?.write(data)
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        readRevision = nil          // (otro tamaño: la próxima lectura recoloca aunque el equipo no haya escrito nada)
        pipe.setSize(cols: newCols, rows: newRows)
        var size = pipe.getWindowSize()
        _ = process?.updateWindowSize(&size)
    }

    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) { view.clearBlock() }
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
    func bell(source: TerminalView) { NSSound.beep() }

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        // (el enlace lo pone el equipo: nada de «ssh://» a donde él quiera)
        if let u = URL(string: link), ["http", "https"].contains(u.scheme ?? "") { NSWorkspace.shared.open(u) }
    }

    // OSC 52: el equipo remoto no lee ni cambia el portapapeles del Mac (podría llevarse una contraseña copiada o
    // dejar una orden maliciosa para pegarla en otro sitio).
    func clipboardCopy(source: TerminalView, content: Data) {}

    func clipboardRead(source: TerminalView) -> Data? { nil }

    func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities { [] }
    func kittyClipboardAvailableMimeTypes(source: TerminalView, location: KittyClipboardLocation) -> [String]? { nil }
    func kittyClipboardRead(source: TerminalView, location: KittyClipboardLocation, mimeType: String) -> KittyClipboardReadResult? { nil }
    func kittyClipboardWrite(source: TerminalView, location: KittyClipboardLocation,
                             content: KittyClipboardWriteContent) -> KittyClipboardWriteResult { .unsupported }
    func kittyClipboardRequestPermission(source: TerminalView,
                                         request: KittyClipboardPermissionRequest) -> KittyClipboardPermissionResult { .deny }
}
