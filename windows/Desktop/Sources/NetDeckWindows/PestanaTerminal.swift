import Dispatch
import Foundation
import NetDeckCore
import SwiftTerm

/// El búfer se usa en el hilo de WinUI. Las escrituras y el cierre de ConPTY se ordenan en su propia cola.
final class PestanaTerminal: TerminalDelegate {
    let title: String
    let route: ConnectionRoute
    private let id = UUID()
    private var process: ConPTYProcess?
    private let puertoSerie: SerialPort?
    private let salida: AsyncStream<Data>
    private let finSerie: AsyncStream<Data>.Continuation?
    /// Pestaña SFTP/FTP (`SFTPPanel.isBrowserTab`), como la del Mac: lo que se ve es el explorador; la consola sftp
    /// (`consola`) arranca la primera vez que se pide (`arrancarConsola`). FTP no tiene consola.
    var explorador: PestanaExplorador?
    var consola = false
    /// Se puede pegar en ella. Con la «Vista gráfica» delante no, como en el Mac: la consola sftp que se abrió antes sigue
    /// detrás y ejecutaría lo pegado sin que se viera.
    var admitePegar: Bool { !closed && (explorador == nil || consola) }
    /// La orden de la consola sftp, hasta que se pide.
    private var consolaPendiente: (executable: String, arguments: [String], environment: [String: String])?
    let perfil: TerminalProfile
    var temaPantalla: Theme?
    var paletaPantalla: PaletaTerminal?
    var filtroPantalla: ScreenLook?
    private let input = DispatchQueue(label: "netdeck.windows.terminal")
    private let colaRegistro = DispatchQueue(label: "netdeck.windows.registro")
    private var registro: SessionLogger?
    var archivoRegistro: URL? { registro?.url }
    private var resaltador: Highlighter?
    private var reader: Task<Void, Never>?
    private(set) var revision = 0 { didSet { mirarEstado() } }
    private(set) var closed = false
    /// Ya ha salido el prompt (el punto de la pestaña pasa de «conectando» a «conectada», como en el Mac).
    private(set) var conectada = false
    /// Ha salido algo mientras no se veía (el «•» de la pestaña).
    private(set) var actividad = false
    /// Se ve ahora (la elegida, o está en la vista dividida): lo fija la ventana al rehacer las pestañas.
    var visible = true { didSet { if visible { actividad = false } } }
    /// Una vez que cambia lo que enseña la pestaña (conectada, actividad): la ventana rehace la tira.
    var alCambiarEstado: (() -> Void)?
    /// El aviso de contraseña pendiente (la llave de la pestaña y «pide contraseña»).
    var avisoClave: PasswordAutomation.Event? {
        didSet { if avisoClave != oldValue { alCambiarEstado?() } }
    }
    private(set) var cursorVisible = true
    /// Una vez, si ssh no se entiende con un equipo viejo (`LegacySSH`): la ventana ofrece «Equipo antiguo».
    var alRechazoAntiguo: ((LegacySSH.Refusal) -> Void)?
    /// Lo primero que sale (hasta 8 KB): el rechazo de algoritmos llega al conectar, nunca después.
    private var salidaInicial = ""
    private(set) var rechazoVisto = false
    // Fila absoluta anclada mientras el usuario lee el historial. nil sigue la salida en vivo.
    private var historialAncla: Int?
    private var historialLimite = 0

    var historialMaximo: Int { terminal.getTopVisibleRow() }
    var historialFila: Int {
        guard !terminal.isCurrentBufferAlternate, let historialAncla else { return historialMaximo }
        return min(historialMaximo, max(0, historialAncla - terminal.buffer.totalLinesTrimmed))
    }
    var viendoHistorial: Bool { historialFila < historialMaximo }

    func irAlHistorial(_ fila: Int) {
        historialAncla = fila >= historialMaximo ? nil : terminal.buffer.totalLinesTrimmed + max(0, fila)
    }

    func aplicarHistorial(_ lineas: Int) {
        guard historialLimite != lineas else { return }
        historialLimite = lineas
        terminal.changeScrollback(lineas)
    }
    private(set) lazy var terminal = Terminal(delegate: self)

    init(route: ConnectionRoute, config: URL?, perfil: TerminalProfile = .init(),
         contrasenaAutomatica: Bool = true, ofrecerGuardar: Bool = true, enviarIdioma: Bool = false) throws {
        title = route.title
        self.route = route
        self.perfil = perfil
        if let linea = route.serial {
            let (salida, fin) = AsyncStream<Data>.makeStream()
            process = nil
            self.salida = salida
            finSerie = fin
            puertoSerie = try SerialPort(linea, queue: DispatchQueue(label: "netdeck.windows.serie"),
                onData: { fin.yield(Data($0)) }, onClose: { motivo in
                    fin.yield(Data("\r\n[NetDeck] \(motivo)\r\n".utf8))
                    fin.finish()
                })
            let aviso = L("\(linea.device) a \(String(linea.speed)) \(linea.frame) · para salir, cierra la pestaña")
            fin.yield(Data("\u{1b}[38;5;51m[NetDeck] \(aviso)\u{1b}[0m\r\n".utf8))
            return
        }
        puertoSerie = nil
        finSerie = nil
        let inherited = ProcessInfo.processInfo.environment
        let demo = inherited["NETDECK_DESKTOP_DEMO"] == "1"
        let isolated = !(inherited["NETDECK_HOME"] ?? "").isEmpty
        let configFile = demo || isolated ? config?.path ?? "NUL" : nil
        var command = route.command(sharing: nil, configFile: configFile)
        if demo, route.isLocal, command.executable.lowercased().hasSuffix("powershell.exe") {
            command.arguments += ["-NoLogo", "-NoProfile", "-NoExit", "-Command", "function prompt { 'PS-DEMO> ' }"]
        }
        // (Ajustes → General → Conexiones: «Enviar el idioma de Windows a los servidores»)
        var environment = TerminalEnvironment.prepare(inherited, forSSH: !route.isLocal,
                                                      sendLocale: enviarIdioma)
        let helper = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
            .appendingPathComponent("NetDeckAskpass.exe")
        // (sftp es ssh por debajo: la consola de una pestaña SFTP también usa el askpass)
        if !demo, (route.transport == .ssh || route.transport == .sftp || (route.transport == .telnet && !route.jumps.isEmpty)),
           FileManager.default.fileExists(atPath: helper.path) {
            var askpass = Askpass.environment(executable: helper.path, configPath: config?.path, session: id,
                                              manual: !contrasenaAutomatica, profile: route.sessionName, route: route)
            if !ofrecerGuardar { askpass[Askpass.noOfferSaveFlag] = "1" }
            environment.merge(askpass) { _, value in value }
        }
        if SFTPPanel.isBrowserTab(route) {
            // (sin proceso hasta que se pide la consola: lo que escriba llegará por este mismo canal)
            let (salida, fin) = AsyncStream<Data>.makeStream()
            self.salida = salida
            finConsola = fin
            if SFTPPanel.offersConsole(route) { consolaPendiente = (command.executable, command.arguments, environment) }
            return
        }
        // (la local, en tu carpeta como en el Mac, y no en la de la app o en la que se lanzó)
        let process = try ConPTYProcess(executable: command.executable, arguments: command.arguments,
                                        environment: environment,
                                        currentDirectory: route.isLocal ? inherited["USERPROFILE"] : nil)
        self.process = process
        salida = process.output
    }

    private var finConsola: AsyncStream<Data>.Continuation?

    /// La consola sftp de una pestaña SFTP, la primera vez que se pide (luego, la misma). Error si no se puede lanzar
    /// (`launchProblem`: falta sftp.exe) o la pestaña no tiene consola.
    func arrancarConsola() throws {
        guard process == nil, !closed else { return }
        guard let pendiente = consolaPendiente, let fin = finConsola else {
            throw RemoteError(L("FTP no tiene consola: usa la vista gráfica"))
        }
        if let problema = route.launchProblem() { throw RemoteError(problema) }
        let process = try ConPTYProcess(executable: pendiente.executable, arguments: pendiente.arguments,
                                        environment: pendiente.environment,
                                        currentDirectory: pendiente.environment["USERPROFILE"])   // (ahí deja `get` lo que baja)
        self.process = process
        consolaPendiente = nil
        let (cols, rows) = (terminal.cols, terminal.rows)
        input.async { process.resize(cols: cols, rows: rows) }
        let terminado = L("La consola sftp ha terminado: la vista gráfica sigue conectada")
        Task.detached {
            for await datos in process.output { fin.yield(datos) }
            // (la pestaña no se cierra: es del explorador, que sigue con su propia conexión)
            fin.yield(Data("\r\n\u{1b}[38;5;51m[NetDeck] \(terminado)\u{1b}[0m\r\n".utf8))
        }
    }

    func observe(enqueue: @escaping (@escaping () -> Void) -> Bool, changed: @escaping () -> Void) {
        let output = salida
        reader = Task.detached { [weak self] in
            for await data in output {
                guard !Task.isCancelled, enqueue({ [weak self] in
                    guard let self, !self.closed else { return }
                    if let registro = self.registro {
                        self.colaRegistro.async { registro.feed(Array(data)[...]) }
                    }
                    let anterior = self.terminal.isCurrentBufferAlternate
                    self.terminal.feed(byteArray: self.resaltador?.process(data) ?? Array(data))
                    if self.terminal.isCurrentBufferAlternate != anterior { self.historialAncla = nil }
                    self.mirarRechazoAntiguo(data)
                    self.revision &+= 1
                    changed()
                }) else { return }
            }
            if !Task.isCancelled {
                _ = enqueue { [weak self] in
                    guard let self, !self.closed else { return }
                    self.close()
                    changed()
                }
            }
        }
    }

    /// El estado del punto de la pestaña, como `tabStatus(notice:)` del Mac: con explorador (y sin la consola delante),
    /// el de su conexión; si no, el del terminal (`TabStatus`, la regla del núcleo).
    func estadoPestana(aviso: Bool = false) -> TabStatus {
        if let explorador, !consola { return explorador.explorador.punto }
        return .terminal(exited: closed, connected: conectada, passwordNotice: aviso)
    }

    private func mirarEstado() {
        var cambio = false
        // (ConPTY manda secuencias al arrancar que no pintan nada: eso no es «salida nueva»)
        if !visible, !actividad, !screen.allSatisfy(\.isWhitespace) { actividad = true; cambio = true }
        if !conectada, !closed {
            let fila = terminal.buffer.totalLinesTrimmed + terminal.getTopVisibleRow() + terminal.getCursorLocation().y
            let linea = terminal.getScrollInvariantLine(row: fila)?.textoWindows.trimmingCharacters(in: .whitespaces) ?? ""
            if PromptRule.isPrompt(linea, custom: PromptRule(perfil.prompt)) {
                conectada = true
                cambio = true
            }
        }
        if cambio { alCambiarEstado?() }
    }

    /// Demo: pinta `datos` como si llegaran del equipo (con su resaltado) y devuelve lo que ha salido hacia el terminal.
    func mostrarMuestra(_ datos: Data) -> [UInt8] {
        let salida = resaltador?.process(datos) ?? Array(datos)
        terminal.feed(byteArray: Array("\u{1b}[2J\u{1b}[H".utf8) + salida)
        revision &+= 1
        return salida
    }

    private func mirarRechazoAntiguo(_ data: Data) {
        guard !rechazoVisto, salidaInicial.utf8.count < 8192 else { return }
        salidaInicial += String(decoding: data, as: UTF8.self)
        guard let rechazo = LegacySSH.refusal(in: salidaInicial) else { return }
        rechazoVisto = true
        salidaInicial = ""
        alRechazoAntiguo?(rechazo)
    }

    var screen: String {
        (0..<terminal.rows).map {
            lineaVisible($0)?.textoWindows ?? ""
        }.joined(separator: "\n")
    }

    func buscarHistorial(_ consulta: String) -> (lines: [String], total: Int) {
        let texto = consulta.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !texto.isEmpty else { return ([], 0) }
        let primera = terminal.buffer.totalLinesTrimmed
        let fin = primera + terminal.getTopVisibleRow() + terminal.rows
        var lineas: [String] = []
        var total = 0
        // Primero las coincidencias recientes, incluidas las que ya han salido de la pantalla.
        for fila in (primera..<fin).reversed() {
            guard let linea = terminal.getScrollInvariantLine(row: fila)?.textoWindows, linea.localizedCaseInsensitiveContains(texto) else { continue }
            total += 1
            if lineas.count < 200 { lineas.append("\(fila + 1)  \(linea)") }
        }
        return (Array(lineas.reversed()), total)
    }

    /// Pone los colores de un tema en el terminal (paleta ANSI, texto, fondo y cursor). nil: no toca nada.
    func apply(palette: PaletaTerminal) {
        terminal.installPalette(colors: palette.ansi.map(PaletaTerminal.swiftTerm))
        terminal.foregroundColor = PaletaTerminal.swiftTerm(palette.texto)
        terminal.backgroundColor = PaletaTerminal.swiftTerm(palette.fondo)
        terminal.cursorColor = PaletaTerminal.swiftTerm(palette.cursor)
    }

    func resaltar(_ config: HighlightConfig?) {
        guard let config else {
            resaltador = nil
            return
        }
        if let resaltador {
            resaltador.rules = config.rules
            resaltador.palette = config.palette
        } else {
            resaltador = Highlighter(rules: config.rules, palette: config.palette)
        }
    }

    private func lineaVisible(_ fila: Int) -> BufferLine? {
        terminal.getScrollInvariantLine(row: terminal.buffer.totalLinesTrimmed + historialFila + fila)
    }

    /// Una fila de pantalla como la piden `BlockSelection` y `WordSelection`: el texto y el ancho de cada celda.
    func filaConAnchos(_ row: Int) -> (text: String, cellWidths: [Int]) {
        guard let linea = lineaVisible(row) else { return ("", []) }
        return (linea.textoWindows, (0..<terminal.cols).map { Int(linea[$0].width) })
    }

    /// El carácter bajo el cursor y las columnas que ocupa, para pintarlo invertido dentro del bloque del cursor.
    func celdaCursor() -> (texto: String, columnas: Int) {
        let punto = terminal.getCursorLocation()
        guard punto.x >= 0, punto.x < terminal.cols, let linea = lineaVisible(punto.y) else { return (" ", 1) }
        let celda = linea[punto.x]
        let letra = celda.getCharacter()
        return (letra == "\u{0}" ? " " : String(letra), max(1, Int(celda.width)))
    }

    /// La fila absoluta (la invariante de SwiftTerm, que no cambia al desplazar ni al llegar salida) de la primera fila de
    /// pantalla. La selección se guarda así para que siga en su texto al mover la rueda o al llegar más salida.
    var primeraFilaAbsoluta: Int { terminal.buffer.totalLinesTrimmed + historialFila }

    /// Como `filaConAnchos`, pero de una fila absoluta.
    func filaAbsolutaConAnchos(_ fila: Int) -> (text: String, cellWidths: [Int]) {
        guard let linea = terminal.getScrollInvariantLine(row: fila) else { return ("", []) }
        return (linea.textoWindows, (0..<terminal.cols).map { Int(linea[$0].width) })
    }

    /// De la primera celda del historial a la última de la pantalla, en filas absolutas («Seleccionar todo»).
    var todoElTexto: (desde: (row: Int, col: Int), hasta: (row: Int, col: Int)) {
        let primera = terminal.buffer.totalLinesTrimmed
        return ((primera, 0), (primera + terminal.getTopVisibleRow() + terminal.rows - 1, terminal.cols))
    }

    /// El texto entre dos celdas en filas absolutas. Lo que ya ha salido del historial (más viejo que su límite) no está.
    func textoSeleccion(desde: (row: Int, col: Int), hasta: (row: Int, col: Int), rectangular: Bool) -> String {
        let recorte = terminal.buffer.totalLinesTrimmed
        if rectangular {
            let bloque = BlockSelection(from: desde, to: hasta)
            let filas = max(bloque.rows.lowerBound, recorte)...max(bloque.rows.upperBound, recorte)
            let relativo = BlockSelection(from: (0, bloque.cols.lowerBound),
                                          to: (filas.count - 1, bloque.cols.upperBound))
            return relativo.text(of: filas.map(filaAbsolutaConAnchos))
        }
        var (a, b) = desde <= hasta ? (desde, hasta) : (hasta, desde)
        if a.row < recorte { a = (recorte, 0) }
        guard b.row >= a.row else { return "" }
        return terminal.getText(start: Position(col: a.col, row: a.row - recorte),
                                end: Position(col: b.col, row: b.row - recorte))
    }

    /// Agrupa celdas contiguas con el mismo estilo de texto.
    func coloredLines(_ palette: PaletaTerminal) -> [[SegmentoColor]] {
        (0..<terminal.rows).map { row in
            guard let linea = lineaVisible(row) else { return [] }
            var segments: [SegmentoColor] = []
            for col in 0..<terminal.cols {
                let cell = linea[col]
                guard cell.width != 0 else { continue }   // (0: la mitad de un ancho doble)
                let letter = cell.getCharacter()
                let character = letter == "\u{0}" ? " " : String(letter)
                let style = cell.attribute.style
                let color = palette.color(cell.attribute.fg)
                let fondo = cell.attribute.bg == .defaultInvertedColor ? nil : palette.color(cell.attribute.bg)
                let inverso = style.contains(.inverse)
                let segment = SegmentoColor(texto: character, color: inverso ? fondo ?? palette.fondo : color,
                                            fondo: inverso ? color ?? palette.texto : fondo,
                                            columnas: Int(cell.width), bold: style.contains(.bold),
                                            italic: style.contains(.italic), underline: style.contains(.underline))
                if let last = segments.last, last.mismoEstilo(segment) {
                    segments[segments.count - 1].texto += character
                    segments[segments.count - 1].columnas += segment.columnas
                } else {
                    segments.append(segment)
                }
            }
            while let last = segments.last, last.fondo == nil {
                let trimmed = String(last.texto.reversed().drop { $0 == " " }.reversed())
                if trimmed.isEmpty {
                    segments.removeLast()
                } else {
                    segments[segments.count - 1].texto = trimmed
                    segments[segments.count - 1].columnas -= last.texto.count - trimmed.count
                    break
                }
            }
            return segments
        }
    }

    func empezarRegistro(en carpeta: URL, encolar: @escaping (@escaping () -> Void) -> Void,
                         alFallar: @escaping (String) -> Void) throws {
        guard registro == nil, !closed else { return }
        let nuevo = try SessionLogger(directory: carpeta, name: route.sessionName ?? title, host: route.target.description)
        registro = nuevo
        nuevo.onFailure = { [weak self, weak nuevo] motivo in
            encolar {
                guard let self, let nuevo, self.registro === nuevo else { return }
                self.pararRegistro()
                alFallar(motivo)
            }
        }
    }

    func pararRegistro() {
        guard let registro else { return }
        self.registro = nil
        colaRegistro.async { registro.close() }
    }

    func write(_ text: String) {
        guard !closed, !text.isEmpty else { return }
        historialAncla = nil
        terminal.sendUserInput(Array(text.utf8)[...])
    }

    /// Pega texto como lo haria un teclado: saltos de linea como Intro y, si el programa lo pide, entre marcas de
    /// «pegado entre corchetes». Se quitan los ESC para que el texto no pueda cerrar la marca antes de tiempo.
    func paste(_ text: String) {
        let plain = text.replacingOccurrences(of: "\u{1b}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\r").replacingOccurrences(of: "\n", with: "\r")
        write(terminal.bracketedPasteMode ? "\u{1b}[200~" + plain + "\u{1b}[201~" : plain)
    }

    func showCursor(source: Terminal) { cursorVisible = true }
    func hideCursor(source: Terminal) { cursorVisible = false }

    func send(source: Terminal, data: ArraySlice<UInt8>) {
        guard !closed, !data.isEmpty else { return }
        if let puertoSerie {
            puertoSerie.write(data)
        } else if let process {
            let bytes = Data(data)
            input.async { try? process.write(bytes) }
        }
    }

    func resize(cols: Int, rows: Int) {
        guard !closed, (cols, rows) != (terminal.cols, terminal.rows) else { return }
        terminal.resize(cols: cols, rows: rows)
        if let process { input.async { process.resize(cols: cols, rows: rows) } }
    }

    func enviarBreak() { puertoSerie?.sendBreak() }

    func close() {
        guard !closed else { return }
        closed = true
        pararRegistro()
        reader?.cancel()
        reader = nil
        puertoSerie?.close()
        finSerie?.finish()
        finConsola?.finish()
        explorador?.cerrar()
        input.async { [process, id] in
            process?.terminate()
            _ = Askpass.takeAttempts(session: id)
        }
    }
}

/// Búfer de SwiftTerm leído en el mismo hilo que recibe la salida de ConPTY.
@MainActor
final class EntradaMacro: TerminalIO {
    let tab: PestanaTerminal
    let promptRule: PromptRule?

    init(tab: PestanaTerminal, promptRule: PromptRule?) {
        self.tab = tab
        self.promptRule = promptRule
    }

    var revision: Int { tab.revision }
    var cursorRow: Int {
        let terminal = tab.terminal
        return terminal.buffer.totalLinesTrimmed + terminal.getTopVisibleRow() + terminal.getCursorLocation().y
    }

    var cursorLine: String { lines(from: cursorRow).last ?? "" }

    func lines(from row: Int) -> [String] {
        let last = cursorRow
        let first = max(row, tab.terminal.buffer.totalLinesTrimmed)
        guard first <= last else { return [] }
        return (first...last).compactMap {
            tab.terminal.getScrollInvariantLine(row: $0)?.textoWindows
        }
    }

    func send(bytes: [UInt8]) {
        tab.write(String(decoding: bytes, as: UTF8.self))
    }
}

private extension BufferLine {
    var textoWindows: String {
        // SwiftTerm puede dejar NUL al redistribuir líneas. WinUI cortaría todo el TextBlock en ese carácter.
        translateToString(trimRight: true, skipNullCellsFollowingWide: true)
            .replacingOccurrences(of: "\0", with: " ")
    }
}
