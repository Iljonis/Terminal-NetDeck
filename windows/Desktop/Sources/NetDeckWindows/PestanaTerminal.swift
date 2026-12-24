import Dispatch
import Foundation
import NetDeckCore
import SwiftTerm

/// Una pestaña, como `TerminalSession` del Mac: su conexión (ConPTY o el puerto serie), su búfer y lo que se sabe de ella. El
/// búfer se usa en el hilo de WinUI; las escrituras y el cierre de ConPTY se ordenan en su propia cola. Lo que pasa en la
/// conexión lo lleva `ConnectionWatch`, el mismo del Mac (`PestanaTerminal+Conexion.swift`).
/// (`@unchecked`: sólo se toca desde ese hilo)
final class PestanaTerminal: TerminalDelegate, @unchecked Sendable {
    let id = UUID()
    let title: String
    /// Cambia si hay que pasar a «ssh en el salto» (el salto no deja reenviar).
    var route: ConnectionRoute
    private let config: URL?
    let gate: AutomationGate
    /// (la demo pone la suya, con contraseñas de mentira)
    var passwords: PasswordAutomation
    let ledger: CredentialLedger
    /// Los Ajustes que cuentan al conectar, leídos cada vez: al reconectar o al entrar por el salto a mano, no los de cuando se abrió.
    var ajustes: () -> (automatica: Bool, guardar: Bool, idioma: Bool) = { (true, true, false) }
    /// Ajustes → Contraseñas → «Ofrecer guardar la que escribo yo».
    var ofreceGuardar: () -> Bool = { false }
    /// Contraseña escrita, pedida o fallida: la ventana pone la llave en la pestaña y lo dice.
    var alSuceso: ((PasswordAutomation.Event) -> Void)?
    /// La que ha escrito el usuario en un «Password:» ha valido.
    var alEntrar: ((TypedPassword.Candidate) -> Void)?
    /// La consola serie no se abre: el aviso «✗ …», ya escrito.
    var alFallar: ((String) -> Void)?
    /// Lo que pregunta su conexión (la clave del equipo ha cambiado, entrar por el salto a mano).
    var alPreguntar: (@MainActor (ConnectionQuestion) async -> Bool)?
    /// Su ruta escribiendo el ssh en el salto; nil: no se puede.
    var porElSalto: (() -> ConnectionRoute?)?

    private var process: ConPTYProcess?
    private var puertoSerie: SerialPort?
    private var reader: Task<Void, Never>?
    private var encolar: (@escaping () -> Void) -> Bool = { _ in false }
    private var cambiado: () -> Void = {}
    /// El número de la conexión en curso: lo que llegue tarde de una anterior se ignora.
    private(set) var connection = 0
    /// Ya se ha conectado una vez (la consola de una pestaña SFTP espera a que se pida).
    var iniciada = false
    /// Su conexión ha terminado o no ha arrancado (`exited` del Mac): sigue en su sitio, Intro reconecta y Esc la cierra.
    private(set) var closed = false { didSet { if closed != oldValue { alCambiarEstado?() } } }
    /// Se ha quitado la pestaña: ya no se le escribe ni se le pregunta nada.
    private(set) var cerrada = false
    /// Ya ha salido el prompt (el punto de la pestaña pasa de «conectando» a «conectada», como en el Mac).
    var loggedIn = false { didSet { if loggedIn != oldValue { alCambiarEstado?() } } }
    var anywayConfirmed = false
    var askedToSave = false
    /// En qué equipo se está y cómo se llama la pestaña.
    var place = TabPlace() { didSet { if place != oldValue { alCambiarEstado?() } } }
    /// Las filas del búfer, leídas por partes y con filas absolutas que no retroceden (`BufferRows`), y la revisión de la
    /// última lectura (sin salida nueva no se vuelve a leer).
    var filas = BufferRows()
    var leida: Int?
    @MainActor private(set) lazy var watch = ConnectionWatch(self) { [weak self] in self?.archivoConfig }

    /// Pestaña SFTP/FTP (`SFTPPanel.isBrowserTab`), como la del Mac: lo que se ve es el explorador; la consola sftp
    /// (`consola`) arranca la primera vez que se pide. FTP no tiene consola.
    var explorador: PestanaExplorador?
    var consola = false
    /// Se puede pegar en ella. Con la «Vista gráfica» delante no, como en el Mac: la consola sftp que se abrió antes sigue
    /// detrás y ejecutaría lo pegado sin que se viera.
    var admitePegar: Bool { !closed && showsTerminal }
    var perfil: TerminalProfile { didSet { promptRule = PromptRule(perfil.prompt) } }
    private(set) var promptRule: PromptRule?
    var temaPantalla: Theme?
    var paletaPantalla: PaletaTerminal?
    var filtroPantalla: ScreenLook?
    private let input = DispatchQueue(label: "netdeck.windows.terminal")
    private let colaRegistro = DispatchQueue(label: "netdeck.windows.registro")
    private var registro: SessionLogger?
    var archivoRegistro: URL? { registro?.url }
    private var resaltador: Highlighter?
    private(set) var revision = 0 { didSet { mirarActividad() } }
    /// Ha salido algo mientras no se veía (el «•» de la pestaña).
    private(set) var actividad = false
    /// Se ve ahora (la elegida, o está en la vista dividida): lo fija la ventana al rehacer las pestañas.
    var visible = true { didSet { if visible { actividad = false } } }
    /// Una vez que cambia lo que enseña la pestaña (conectada, terminada, equipo, actividad): la ventana la repinta.
    var alCambiarEstado: (() -> Void)?
    /// El aviso de contraseña pendiente (la llave de la pestaña y «pide contraseña»).
    var avisoClave: PasswordAutomation.Event? {
        didSet { if avisoClave != oldValue { alCambiarEstado?() } }
    }
    private(set) var cursorVisible = true
    /// Una vez por conexión, si ssh no se entiende con un equipo viejo (`LegacySSH`): la ventana ofrece «Equipo antiguo».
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
        leida = nil
    }
    private(set) lazy var terminal = Terminal(delegate: self)

    /// Ni arranca ni falla: conecta `conectar()`, y si no se puede, lo dice la propia pestaña.
    init(route: ConnectionRoute, config: URL?, perfil: TerminalProfile = .init(), modo: PasswordAutomation.Mode,
         ledger: CredentialLedger) {
        title = route.title
        self.route = route
        self.config = config
        self.perfil = perfil
        self.ledger = ledger
        promptRule = PromptRule(perfil.prompt)
        (gate, passwords) = MainActor.assumeIsolated {
            (AutomationGate(), PasswordAutomation(mode: modo, store: KeychainStore(), ledger: ledger))
        }
        MainActor.assumeIsolated {
            passwords.onlySuggestDevices = route.manualHop == true
            passwords.onRetry = { [weak self] in self?.watch.outputArrived() }
        }
    }

    /// Cómo se llega al hilo de WinUI y qué repinta la ventana (antes de `conectar`).
    func observe(enqueue: @escaping (@escaping () -> Void) -> Bool, changed: @escaping () -> Void) {
        (encolar, cambiado) = (enqueue, changed)
    }

    // MARK: - la conexión

    private static let enDemo = ProcessInfo.processInfo.environment["NETDECK_DESKTOP_DEMO"] == "1"

    /// El ssh_config que se le pasa a ssh: el de las pruebas en la demo o con `NETDECK_HOME`; nil, el de siempre.
    var archivoConfig: String? {
        Self.enDemo || !(ProcessInfo.processInfo.environment["NETDECK_HOME"] ?? "").isEmpty ? config?.path ?? "NUL" : nil
    }

    private func orden() -> (programa: String, argumentos: [String], entorno: [String: String]) {
        let heredado = ProcessInfo.processInfo.environment, ajustes = ajustes()
        var (programa, argumentos) = route.command(sharing: nil, configFile: archivoConfig)
        if Self.enDemo, route.isLocal, programa.lowercased().hasSuffix("powershell.exe") {
            argumentos += ["-NoLogo", "-NoProfile", "-NoExit", "-Command", "function prompt { 'PS-DEMO> ' }"]
        }
        // (Ajustes → General → Conexiones: «Enviar el idioma de Windows a los servidores»)
        var entorno = TerminalEnvironment.prepare(heredado, forSSH: !route.isLocal, sendLocale: ajustes.idioma)
        let ayudante = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
            .appendingPathComponent("NetDeckAskpass.exe").path
        // (sftp es ssh por debajo: la consola de una pestaña SFTP también usa el askpass)
        if !Self.enDemo, route.transport == .ssh || route.transport == .sftp || (route.transport == .telnet && !route.jumps.isEmpty),
           FileManager.default.fileExists(atPath: ayudante) {
            var askpass = Askpass.environment(executable: ayudante, configPath: config?.path, session: id,
                                              manual: !ajustes.automatica, profile: route.sessionName, route: route)
            if !ajustes.guardar { askpass[Askpass.noOfferSaveFlag] = "1" }
            entorno.merge(askpass) { $1 }
        }
        return (programa, argumentos, entorno)
    }

    /// Otra conexión en la misma pestaña (o la primera). Lo que falle lo dice quien llama (`falla`).
    func lanzar() throws {
        connection += 1
        let n = connection
        closed = false
        salidaInicial = ""
        rechazoVisto = false
        historialAncla = nil
        if route.transport == .serial { return try abrirPuerto(n) }
        let (programa, argumentos, entorno) = orden()
        guardarPantalla()
        // (la local y la consola sftp, en tu carpeta como en el Mac: ahí deja `get` lo que baja)
        let proceso = try ConPTYProcess(executable: programa, arguments: argumentos, environment: entorno,
                                        cols: terminal.cols, rows: terminal.rows,
                                        currentDirectory: route.isLocal || SFTPPanel.offersConsole(route) ? entorno["USERPROFILE"] : nil)
        process = proceso
        let salida = proceso.output, encolar = encolar
        reader = Task.detached { [weak self, weak proceso] in
            for await datos in salida {
                guard !Task.isCancelled, encolar({ [weak self] in self?.recibir(datos, n) }) else { return }
            }
            let codigo = proceso?.exitCode
            if !Task.isCancelled { _ = encolar { [weak self] in self?.terminado(codigo, n) } }
        }
        DebugLog.log("pestaña", "«\(title)» #\(n) arranca: \(programa) \(argumentos.joined(separator: " "))"
                     + (route.thenCommand.map { " · luego en el salto: «\($0)»" } ?? ""))
    }

    private func abrirPuerto(_ n: Int) throws {
        let linea = route.serial ?? SerialLine(), encolar = encolar       // (sin puerto, `SerialPort` lo rechaza con su motivo)
        puertoSerie = try SerialPort(linea, queue: DispatchQueue(label: "netdeck.windows.serie"), onData: { [weak self] datos in
            let datos = Data(datos)
            _ = encolar { self?.recibir(datos, n) }
        }, onClose: { [weak self] motivo in
            _ = encolar {
                guard let self, n == self.connection else { return }
                self.say("\r\n\u{1b}[38;5;204m[NetDeck] \(motivo)\u{1b}[0m")
                self.terminado(nil, n)
            }
        })
        DebugLog.log("pestaña", "«\(title)» #\(n) abre el puerto serie \(linea.annotation)")
    }

    /// ConPTY empieza borrando la pantalla y pintando desde arriba: lo que se ve pasa antes al historial, para no perderlo al
    /// reconectar (en el Mac se queda donde estaba).
    // no verificado en Windows
    private func guardarPantalla() {
        if terminal.isCurrentBufferAlternate { terminal.feed(text: "\u{1b}[?1049l") }
        let arriba = terminal.buffer.totalLinesTrimmed + terminal.getTopVisibleRow()
        guard let ultima = (0..<terminal.rows).last(where: {
            terminal.getScrollInvariantLine(row: arriba + $0)?.textoWindows.allSatisfy(\.isWhitespace) == false
        }) else { return }
        // (sin origen relativo ni zona de desplazamiento: al bajar desde la última fila, las de arriba pasan al historial)
        terminal.feed(text: "\u{1b}[?6l\u{1b}[r\u{1b}[0m\u{1b}[\(terminal.rows);1H" + String(repeating: "\n", count: ultima + 1) + "\u{1b}[H")
        leida = nil
    }

    private func recibir(_ datos: Data, _ n: Int) {
        guard n == connection, !closed else { return }
        if let registro { colaRegistro.async { registro.feed(Array(datos)[...]) } }
        let alternativa = terminal.isCurrentBufferAlternate
        terminal.feed(byteArray: resaltador?.process(datos) ?? Array(datos))
        if terminal.isCurrentBufferAlternate != alternativa { historialAncla = nil }
        mirarRechazoAntiguo(datos)
        haSalido()
    }

    private func haSalido() {
        revision &+= 1
        MainActor.assumeIsolated { watch.outputArrived() }
        cambiado()
    }

    private func terminado(_ codigo: Int32?, _ n: Int) {
        guard n == connection, !closed else { return }
        closed = true
        MainActor.assumeIsolated { watch.ended(code: codigo) }
        cambiado()
    }

    /// No ha arrancado: lo que quedara de un intento a medias ya no cuenta.
    func noArranca() {
        connection += 1
        closed = true
    }

    /// En la pantalla, no al equipo (ni al registro).
    func say(_ text: String) {
        guard !cerrada else { return }
        terminal.feed(text: text)
        haSalido()
    }

    /// Se corta y se espera a que termine (`terminado`).
    func stopProcess() { input.async { [process] in process?.terminate() } }

    /// Se suelta la conexión de ahora sin esperar a que diga nada; `luego`, cuando el proceso haya muerto.
    func cortar(_ luego: (@Sendable () -> Void)? = nil) {
        reader?.cancel()
        reader = nil
        puertoSerie?.close()
        puertoSerie = nil
        let proceso = process
        process = nil
        input.async {
            proceso?.terminate()
            luego?()
        }
    }

    /// El estado del punto de la pestaña, como `tabStatus(notice:)` del Mac: con explorador (y sin la consola delante),
    /// el de su conexión; si no, el del terminal (`TabStatus`, la regla del núcleo).
    func estadoPestana(aviso: Bool = false) -> TabStatus {
        if let explorador, !consola { return explorador.explorador.punto }
        return .terminal(exited: closed, connected: loggedIn, passwordNotice: aviso)
    }

    private func mirarActividad() {
        // (ConPTY manda secuencias al arrancar que no pintan nada: eso no es «salida nueva»)
        guard !visible, !actividad, !screen.allSatisfy(\.isWhitespace) else { return }
        actividad = true
        alCambiarEstado?()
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

    /// La barra de buscar de esta pestaña, desde que se abre por primera vez.
    var barraBuscar: BarraBuscarTerminal?

    func filaAbsoluta(_ fila: Int) -> String { terminal.getScrollInvariantLine(row: fila)?.textoWindows ?? "" }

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
                let color = palette.color(cell.attribute.fg, en: terminal)
                let fondo = cell.attribute.bg == .defaultInvertedColor ? nil : palette.color(cell.attribute.bg, en: terminal)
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
        guard registro == nil, !cerrada else { return }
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

    /// Al equipo, tal cual (sin mirar qué se manda: eso, `teclear` y `send(bytes:)`).
    func mandar(_ bytes: [UInt8]) {
        guard !bytes.isEmpty else { return }
        historialAncla = nil
        terminal.sendUserInput(bytes[...])
    }

    /// Lo que se manda al pegar un texto, como lo haría un teclado: saltos de línea como Intro y, si el programa lo pide,
    /// entre marcas de «pegado entre corchetes». Se quitan los ESC para que el texto no pueda cerrar la marca antes de tiempo.
    func bytesDePegar(_ text: String) -> [UInt8] {
        let plain = text.replacingOccurrences(of: "\u{1b}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\r").replacingOccurrences(of: "\n", with: "\r")
        return Array((terminal.bracketedPasteMode ? "\u{1b}[200~" + plain + "\u{1b}[201~" : plain).utf8)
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
        guard !cerrada, (cols, rows) != (terminal.cols, terminal.rows) else { return }
        terminal.resize(cols: cols, rows: rows)
        leida = nil                 // (la próxima lectura recoloca aunque el equipo no haya escrito nada)
        if let process { input.async { process.resize(cols: cols, rows: rows) } }
    }

    func enviarBreak() { puertoSerie?.sendBreak() }

    /// Se quita la pestaña: se corta todo y no se vuelve a escribir en ella.
    func close() {
        guard !cerrada else { return }
        cerrada = true
        pararRegistro()
        explorador?.cerrar()
        avisoClave = nil
        cortar(MainActor.assumeIsolated {
            let luego = watch.retiring()
            gate.abortAll()
            watch.stop()
            return luego
        })
        closed = true
        input.async { [id] in _ = Askpass.takeAttempts(session: id) }
    }
}

private extension BufferLine {
    var textoWindows: String {
        // SwiftTerm puede dejar NUL al redistribuir líneas. WinUI cortaría todo el TextBlock en ese carácter.
        translateToString(trimRight: true, skipNullCellsFollowingWide: true)
            .replacingOccurrences(of: "\0", with: " ")
    }
}
