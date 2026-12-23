import Foundation

/// La pestaña, vista por `ConnectionWatch`: la pantalla (`TerminalIO`), el proceso y las preguntas al usuario.
@MainActor
public protocol ConnectionHost: PendingAuthenticationIO {
    /// Con el que el askpass apunta lo que ha dado.
    var id: UUID { get }
    var title: String { get }
    var route: ConnectionRoute { get }
    var gate: AutomationGate { get }
    var passwords: PasswordAutomation { get }
    var ledger: CredentialLedger { get }
    /// El número de la conexión en curso: lo que quede de una anterior (una pregunta a medias) no toca la de ahora.
    var connection: Int { get }
    /// Ha llegado a su primer prompt (estado visual; no confirma ninguna contraseña por sí mismo).
    var loggedIn: Bool { get set }
    var exited: Bool { get }
    /// El equipo en el que se está y el nombre de la pestaña.
    var place: TabPlace { get set }
    /// Cuántas veces se ha recolocado su búfer (`BufferRows.resyncs`): lo anclado a filas de antes ya no vale.
    var resyncs: Int { get }
    /// Ajustes → Contraseñas → «Ofrecer guardar la que escribo yo»: si no, lo que se teclea ni se mira.
    var offersToSave: Bool { get }
    /// Enseña su terminal (una de SFTP/FTP puede estar en la vista gráfica: ahí no se escriben órdenes).
    var showsTerminal: Bool { get }
    /// Ya se ha confirmado «escribir sin esperar a que la pida» (se pregunta una vez por pestaña).
    var anywayConfirmed: Bool { get set }
    /// Ya se le ha ofrecido guardar la que ha escrito (`TypedOffer`): los saltos no vuelven a preguntar.
    var askedToSave: Bool { get set }
    /// Lo que se teclea ya no es la contraseña que se iba a escribir sola (Esc, la eliges tú…).
    func cancelPasswordContext()
    /// En la pantalla, no al equipo.
    func say(_ text: String)
    func stopProcess()
    /// Otra conexión en la misma pestaña (con `ConnectionWatch.restarting` y `launched`).
    func restart()
    /// Lo mismo, pero por otra ruta: la del salto a mano.
    func enter(_ hop: ConnectionRoute)
    /// Su ruta escribiendo el ssh en el salto (`SessionManager.typedHop`); nil: no se puede.
    func typedHop() -> ConnectionRoute?
    /// false también si la pestaña se cierra mientras se pregunta.
    func ask(_ question: ConnectionQuestion) async -> Bool
    func passwordChanged(_ event: PasswordAutomation.Event)
    /// La que ha escrito el usuario en un «Password:» ha valido (para ofrecer guardarla en el Llavero).
    func entered(with password: TypedPassword.Candidate)
}

public extension ConnectionHost {
    func registerPendingAuthentication(_ ref: CredentialRef, reservation token: UUID) {
        if exited { ledger.release(ref, reservation: token) } else {
            passwords.registerPendingAuthentication(ref, reservation: token)
        }
    }

    func retainPendingAuthentication(_ ref: CredentialRef, reservation token: UUID) {
        passwords.retainPendingAuthentication(ref, reservation: token,
                                              ended: exited || PromptRule.endsNestedLogin(cursorLine, custom: promptRule))
    }
}

/// Lo que pregunta la conexión de una pestaña. `dangerous`: lo de por defecto es «Cancelar».
public struct ConnectionQuestion: Equatable, Sendable {
    public let title: String
    public let message: String
    public let accept: String
    public let dangerous: Bool

    /// La clave del equipo no es la de known_hosts: ¿quitar la vieja y reconectar? Como MobaXterm o SecureCRT, pero
    /// «Cancelar» es lo de por defecto: puede ser alguien interceptando la conexión.
    static func hostKey(_ m: HostKeyMismatch) -> ConnectionQuestion {
        var message = L("La clave que presenta el equipo no es la guardada en known_hosts. Puede que se haya reinstalado o cambiado, o que alguien esté interceptando la conexión (ataque «man in the middle»). Acepta sólo si sabes por qué ha cambiado.")
        if let fp = m.fingerprint { message += "\n\n" + L("Huella de la clave nueva (\(m.keyType ?? "?")): \(fp)") }
        if let f = m.file {
            let place = m.line.map { "\(AppPaths.tilde(f)):\($0)" } ?? AppPaths.tilde(f)
            message += "\n" + L("Clave antigua en \(place)")
        }
        return ConnectionQuestion(title: L("⚠️ La clave del equipo «\(m.host ?? "?")» ha cambiado"), message: message,
                                  accept: L("Aceptar y Actualizar Clave"), dangerous: true)
    }

    /// El salto no deja reenviar (-J): ¿entrar en él y escribir allí «ssh destino»? Se pregunta siempre: un salto hostil
    /// podría provocarlo para ver la contraseña del destino.
    static func hop(_ r: ConnectionRoute, title: String) -> ConnectionQuestion {
        let jump = r.target.description, cmd = r.thenCommand ?? ""
        return ConnectionQuestion(
            title: L("«\(title)»: el salto no deja reenviar (-J)"),
            message: L("Para llegar, la app entraría en «\(jump)» y escribiría allí «\(cmd)». Lo que escribas después (también la contraseña del destino) pasará por la shell de ese salto: hazlo sólo si confías en él. La contraseña del destino no se escribirá sola."),
            accept: L("Entrar por el salto"), dangerous: false)
    }
}

/// La conexión de una pestaña de principio a fin, igual en las dos apps: la orden que se escribe en el salto, la clave del
/// equipo que ha cambiado, el salto que no deja reenviar, en qué equipo se está, las contraseñas que se piden y lo que se
/// dice al terminar.
@MainActor
public final class ConnectionWatch {
    private weak var host: ConnectionHost?
    /// Los known_hosts de una conexión según «ssh -G», y quitar la clave de un equipo de uno de ellos. Los cambian los tests.
    var context: @MainActor (ConnectionRoute) async -> KnownHosts.Context?
    var remove: @MainActor (String, URL) async -> String? = { await KnownHosts.removeInBackground(host: $0, from: $1) }
    /// La última decisión de `ended` que ha tenido que esperar.
    private(set) var ending: Task<Void, Never>?

    /// Fila del búfer al arrancar: lo de antes (otra conexión de la misma pestaña) no cuenta.
    private var launchRow = 0
    private var hopTask: Task<Void, Never>?
    /// Ya se ha escrito el ssh en el salto (lo siguiente que se ve es el destino).
    public private(set) var hopSent = false
    /// ssh ha dicho que el salto rechaza el reenvío; sólo cuenta si además ssh termina con 255.
    private var refusalSeen = false
    /// Ya se ha preguntado por el salto a mano: una vez por pestaña.
    private var hopAsked = false
    /// ssh ha avisado de que la clave del equipo no es la de known_hosts (se pregunta al terminar ssh).
    private var mismatch: HostKeyMismatch?
    /// Tras quitar la clave vieja con tu permiso: la huella que aceptaste. Si al reconectar ssh pregunta por un equipo
    /// nuevo con esa misma huella, se contesta «yes» solo; con otra, se deja la pregunta para ti.
    private var accepted: String?

    /// Sólo las órdenes que salen hacia una shell remota arman la detección de equipos; un banner no la arma.
    private var commands = ConnectionWatch.recorder
    private static var recorder: MacroRecorder { MacroRecorder(allowScreenFallback: true, soloConexiones: true) }
    private var typed = TypedPassword()
    private var seenResyncs = 0
    private var checkScheduled = false
    private var lastCheck = ContinuousClock.now - .seconds(1)
    /// Para el registro de depuración: el principio del id de la pestaña.
    private var tabID: String { host.map { String($0.id.uuidString.prefix(8)) } ?? "?" }

    /// `configFile`: el ssh_config de Ajustes (nil: el de siempre).
    public init(_ host: ConnectionHost, configFile: @escaping @MainActor () -> String?) {
        self.host = host
        context = { await KnownHosts.contextInBackground(for: $0, configFile: configFile()) }
    }

    /// Lo que se puede hacer en una pestaña cerrada.
    private static var hint: String { L(" · \u{1b}[1mIntro\u{1b}[0m reconectar · \u{1b}[1mEsc\u{1b}[0m cerrar la pestaña\r\n") }

    // MARK: - al arrancar

    /// Se va a arrancar: lo que hubiera de la conexión anterior, fuera.
    public func launching() {
        cancelCommand()
        host?.passwords.reset()
    }

    /// Arranca una conexión, la primera u otra en la misma pestaña.
    public func launched() {
        guard let host else { return }
        host.loggedIn = false
        host.place.reconnected()
        hopTask?.cancel()
        hopSent = false
        mismatch = nil
        launchRow = host.cursorRow
        _ = Askpass.takeGiven(session: host.id)      // (lo de una conexión anterior no se confirma con ésta)
        if let command = host.route.thenCommand { typeOnJump(command) }
    }

    public func restarting() {
        hopTask?.cancel()
        refusalSeen = false
        host?.say(L("\r\n\u{1b}[38;5;51m[NetDeck] Reconectando…\u{1b}[0m\r\n"))
    }

    /// No arranca: el motivo, en la pestaña.
    public func failed(_ problem: String) { host?.say("\u{1b}[38;5;204m[NetDeck] \(problem)\u{1b}[0m" + Self.hint) }

    /// La pestaña se cierra.
    public func stop() {
        hopTask?.cancel()
        ending?.cancel()
    }

    /// Salto «a mano»: al salir el prompt del salto, «ssh equipo». Esc lo corta.
    private func typeOnJump(_ command: String) {
        hopTask = Task { [weak self] in
            guard let host = self?.host else { return }
            let title = host.title
            let stop = host.gate.begin()
            defer { host.gate.end(stop) }
            let clock = ContinuousClock()
            let end = clock.now + .seconds(90)
            while clock.now < end, !Task.isCancelled {
                if stop.isTripped { DebugLog.log("salto", "«\(title)»: cancelado con Esc antes de «\(command)»"); return }
                if host.exited { DebugLog.log("salto", "«\(title)»: el salto se ha cerrado antes de su prompt"); return }
                let line = host.cursorLine.trimmingCharacters(in: .whitespaces)
                if !line.hasPrefix(Askpass.marker), DevicePrompt.generic.matches(line) {
                    host.passwords.beginCommand(command, after: host.cursorRow)
                    DebugLog.log("salto", "«\(title)»: prompt del salto «\(line)» → «\(command)»")
                    self?.hopSent = true
                    host.sendLine(command)
                    return
                }
                try? await Task.sleep(for: .milliseconds(250))
            }
            if !Task.isCancelled {
                DebugLog.log("salto", "«\(title)»: sin prompt del salto en 90 s (última línea «\(host.cursorLine)»)")
                host.say(L("\r\n\u{1b}[38;5;204m[NetDeck] El salto no ha llegado a su prompt: escribe tú «\(command)»\u{1b}[0m\r\n"))
            }
        }
    }

    // MARK: - lo que se escribe

    /// Esc, Ctrl+C o una contraseña que se contesta a mano: no se escribe ninguna sola.
    public func cancelCommand() {
        commands = Self.recorder
        host?.passwords.cancelCommand()
    }

    /// Lo que teclea el usuario y sí llega al equipo, antes de mandarlo.
    public func typing(_ bytes: [UInt8]) {
        if let host, host.offersToSave, !host.route.isLocal {
            typed.feed(bytes, cursorLine: host.cursorLine, row: host.cursorRow, above: host.linesAbove(3))
        }
        sending(bytes)
    }

    /// Todo lo que sale hacia el equipo (tecleado, una macro, un botón, MultiExec…), antes de mandarlo: un ssh o un telnet
    /// arma la contraseña del equipo siguiente; cualquier otra orden la desarma.
    public func sending(_ bytes: [UInt8]) {
        guard let host, host.route.transport == .ssh || host.route.transport == .telnet else { return }
        _ = host.cursorRow
        noticeRealignment()
        // (diagnóstico sin lo tecleado: sólo que un Intro no se ha mirado y por qué)
        guard host.loggedIn else {
            if bytes.contains(13) || bytes.contains(10) { DebugLog.log("autopass", "pestaña \(tabID): Intro sin seguir (aún sin su primer prompt)") }
            return
        }
        let skipped = commands.skipped
        commands.feed(bytes, from: host)
        let sent = commands.takeLines()
        for command in sent {
            host.passwords.beginCommand(command, after: host.cursorRow)
            DebugLog.log("autopass", "pestaña \(tabID): \(host.passwords.commandTarget == nil ? "otra orden, contexto cerrado" : "orden de conexión armada")")
        }
        guard sent.isEmpty, commands.skipped > skipped else { return }
        DebugLog.log("autopass", "pestaña \(tabID): orden descartada (\(commands.lastDrop ?? "?"), fila \(host.cursorRow), revisión \(host.revision))")
        // (con un prompt desconocido tampoco se conserva el login anterior al enviar otra orden)
        if !SecretPrompt.asks(host.cursorLine), !PasswordPrompt.isLoginLine(host.cursorLine) { host.passwords.cancelCommand() }
    }

    /// El búfer se ha recolocado (`BufferRows.resync`): se suelta todo lo anclado a filas de antes.
    private func noticeRealignment() {
        guard let host, host.resyncs != seenResyncs else { return }
        seenResyncs = host.resyncs
        DebugLog.log("autopass", "pestaña \(tabID): búfer recolocado (fila \(host.cursorRow))")
        host.passwords.bufferRealigned()
        typed.forget()
        commands.bufferRealigned()
    }

    // MARK: - lo que sale

    /// Ha salido algo: se mira la pantalla, como mucho cada 60 ms (con mucha salida —show tech, tail -f— no se recorre el
    /// búfer en cada trozo que llega).
    public func outputArrived() {
        guard !checkScheduled else { return }
        checkScheduled = true
        let wait = Duration.milliseconds(60) - (ContinuousClock.now - lastCheck)
        Task { [weak self] in
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard let self else { return }
            checkScheduled = false
            lastCheck = .now
            await outputChanged()
        }
    }

    func outputChanged() async {
        guard let host else { return }
        let line = host.cursorLine.trimmingCharacters(in: .whitespaces)
        noticeRealignment()
        if !host.loggedIn {
            readBeforeLogin(host)
            // (con «# @prompt», el suyo; una petición de contraseña/OTP nunca cuenta, la acepte o no la regex. Las
            // credenciales iniciales son de OpenSSH, no del detector de equipos: sus rechazos se resuelven por cuenta al
            // terminar o al repreguntar)
            if !host.exited, PromptRule.isPrompt(line, custom: host.promptRule) { host.loggedIn = true }
        }
        // (una copia: sólo se toca la de la pestaña si cambia, que la vista la está mirando)
        var place = host.place
        if place.follow(line, arrived: host.loggedIn && (host.route.thenCommand == nil || hopSent)), let d = place.device {
            let name = host.place.customTitle
            host.place = place
            // (lo que hubiera a medias en la línea, o el último Intro, era del equipo de antes)
            commands.resetLine()
            if host.route.thenCommand != nil || d != host.route.target.host { DebugLog.log("pestaña", "«\(host.title)» → equipo «\(d)»") }
            if let name, place.customTitle == nil {
                DebugLog.log("pestaña", "«\(host.title)»: prompt de otro equipo («\(d)»), deja el nombre «\(name)»")
            }
        }
        if let e = await host.passwords.observe(host, gate: host.gate) {
            DebugLog.log("contraseña", "«\(host.title)»: \(e)")
            host.passwordChanged(e)
        }
        if let c = typed.resolve(lines: { host.lines(from: $0) }, cursorLine: host.cursorLine, row: host.cursorRow) {
            host.entered(with: c)
        }
    }

    /// Aún no hay prompt: lo que ssh dice del salto y de la clave del equipo.
    private func readBeforeLogin(_ host: ConnectionHost) {
        if canEnterByHop, !refusalSeen, ConnectionRoute.forwardingRefused(host.lines(from: max(0, host.cursorRow - 6))) {
            refusalSeen = true                 // (se decide al terminar ssh: el texto solo lo podría poner el salto)
        }
        if checksHostKey, mismatch?.host == nil, let m = HostKeyMismatch.detect(host.lines(from: launchRow)) {
            mismatch = m
            // (sin «StrictHostKeyChecking» ssh seguiría, sin contraseñas: se corta y se pregunta al terminar)
            if m.host != nil || m.failed || host.lines(from: launchRow).contains(where: { $0.contains("to avoid man-in-the-middle attacks") }) {
                if !host.exited { host.stopProcess() }
            }
        }
        if let fp = accepted, let shown = KnownHosts.newHostPrompt(host.lines(from: launchRow)) {
            accepted = nil
            if shown == fp {
                DebugLog.log("known_hosts", "«\(host.title)»: la clave nueva es la aceptada (\(fp)) → yes")
                host.sendLine("yes")
            } else {
                DebugLog.log("known_hosts", "«\(host.title)»: la clave al reconectar (\(shown)) no es la aceptada (\(fp))")
                host.say(L("\r\n\u{1b}[38;5;204m[NetDeck] ¡Ojo! La huella no es la que aceptaste: contesta tú\u{1b}[0m\r\n"))
            }
        }
    }

    /// ssh habla con los known_hosts de este equipo: ssh y la consola sftp, sin salto «a mano» (ahí el ssh es el del salto).
    private var checksHostKey: Bool {
        guard let route = host?.route else { return false }
        return !route.isLocal && (route.transport == .ssh || route.transport == .sftp) && route.thenCommand == nil
    }

    private var canEnterByHop: Bool {
        guard let host else { return false }
        return !hopAsked && !host.loggedIn && host.route.thenCommand == nil && !host.route.jumps.isEmpty
    }

    // MARK: - al terminar

    /// Se va a cortar el proceso: lo que haya que soltar cuando haya muerto de verdad (una contraseña enviada sigue
    /// reservada hasta entonces).
    public func retiring() -> (@Sendable () -> Void)? {
        commands = Self.recorder
        return host?.passwords.connectionCleanup()
    }

    /// El proceso ha terminado. `code` nil: no se sabe (una consola serie).
    public func ended(code: Int32?) {
        guard let host else { return }
        commands = Self.recorder
        typed.forget()
        host.passwords.connectionEnded()
        host.gate.abortAll()
        hopTask?.cancel()
        let connection = host.connection
        guard !host.loggedIn, checksHostKey && code != 0 || canEnterByHop && code == 255 else { return closed(connection, code) }
        ending = Task { [weak self] in
            // (lo último que ha escrito ssh puede no haberse mirado aún: un momento para que llegue y se decide con la pantalla)
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { await self?.decide(connection, code) }
        }
    }

    private func decide(_ connection: Int, _ code: Int32?) async {
        guard let host, connection == host.connection else { return }
        if checksHostKey, let m = mismatch ?? HostKeyMismatch.detect(host.lines(from: launchRow)),
           m.host.map(KnownHosts.isValidHost) ?? true {
            return await hostKeyChanged(m, connection, code)
        }
        if canEnterByHop, code == 255 {
            if !refusalSeen { refusalSeen = ConnectionRoute.forwardingRefused(host.lines(from: max(0, host.cursorRow - 8))) }
            if refusalSeen, await enterByHop(connection) { return }
        }
        closed(connection, code)
    }

    /// La clave del equipo ha cambiado: no se ha conectado. Se pregunta (puede ser alguien en medio); si aceptas, se
    /// quita la vieja de known_hosts (como «ssh-keygen -R») y se reconecta solo.
    private func hostKeyChanged(_ m: HostKeyMismatch, _ connection: Int, _ code: Int32?) async {
        guard let host else { return }
        mismatch = nil
        // (sin «Host key for … has changed», el equipo lo dice «ssh -G» al comprobarlo, no la pestaña)
        let named = m.host ?? host.route.target.host
        DebugLog.log("known_hosts", "«\(host.title)»: la clave de \(named) ha cambiado (\(m.fingerprint ?? "sin huella"))")
        host.say(L("\r\n\u{1b}[38;5;204m[NetDeck] La clave del equipo «\(named)» ha cambiado: no se ha conectado\u{1b}[0m\r\n"))
        // (antes de preguntar: que el aviso sea de esta conexión y su known_hosts, según «ssh -G»)
        let found = await context(host.route)
        guard connection == host.connection else { return }
        let target: (host: String, file: URL)
        switch found.map({ KnownHosts.verify(m, against: $0) })
            ?? .failure(KnownHosts.Refused(message: L("«ssh -G» no ha dicho qué known_hosts usa esta conexión"))) {
        case .success(let t): target = t
        case .failure(let why):
            ErrorLog.warning("known_hosts", "«\(host.title)»: no se limpia la clave de \(named): \(why.message)")
            host.say(L("\u{1b}[38;5;204m[NetDeck] No se toca known_hosts: \(why.message)\u{1b}[0m"))
            return closed(connection, code)
        }
        var shown = m
        shown.host = target.host
        shown.file = target.file.path
        let ok = await host.ask(.hostKey(shown))
        guard connection == host.connection else { return }       // (mientras preguntaba, se ha reconectado)
        guard ok else {
            DebugLog.log("known_hosts", "«\(host.title)»: clave de \(target.host) no aceptada")
            host.say(L("\u{1b}[38;5;204m[NetDeck] known_hosts no se ha tocado\u{1b}[0m"))
            return closed(connection, code)
        }
        if let err = await remove(target.host, target.file) {
            ErrorLog.error("known_hosts", "no se ha podido quitar la clave de \(target.host) de \(AppPaths.tilde(target.file.path)): \(err)")
            host.say(L("\u{1b}[38;5;204m[NetDeck] No se ha podido quitar la clave vieja: \(err)\u{1b}[0m"))
            return closed(connection, code)
        }
        guard connection == host.connection else { return }
        accepted = m.fingerprint
        host.say(L("\u{1b}[38;5;51m[NetDeck] Clave vieja de «\(target.host)» quitada de \(AppPaths.tilde(target.file.path))\u{1b}[0m"))
        host.restart()
    }

    /// El salto no deja reenviar (-J) y ssh ha terminado con 255: con tu permiso, se abre el salto y se escribe allí el
    /// ssh. Ahí la contraseña del destino pasa por la shell del salto: sólo se sugiere, no se escribe sola.
    /// true = se encarga (no se dice «Sesión cerrada»).
    private func enterByHop(_ connection: Int) async -> Bool {
        guard let host else { return false }
        hopAsked = true
        Askpass.takeGiven(session: host.id).forEach(host.ledger.confirmDirect)      // (el salto sí ha entrado: el fallo es al abrir el canal)
        guard let r = host.typedHop() else {
            DebugLog.log("salto", "«\(host.title)»: -J rechazado y no hay forma de escribirlo en el salto")
            return false
        }
        let ok = await host.ask(.hop(r, title: host.title))
        guard connection == host.connection else { return true }  // (mientras preguntaba, se ha reconectado)
        guard ok else {
            DebugLog.log("salto", "«\(host.title)»: -J rechazado; el salto a mano no se ha aceptado")
            host.say(L("\r\n\u{1b}[38;5;204m[NetDeck] El salto no deja reenviar (-J) y no se ha entrado por él\u{1b}[0m") + Self.hint)
            return true
        }
        DebugLog.log("salto", "«\(host.title)»: -J rechazado por el salto → abro «\(r.command.arguments.joined(separator: " "))» y escribo «\(r.thenCommand ?? "")»")
        host.say(L("\r\n\u{1b}[38;5;221m[NetDeck] El salto no deja reenviar (-J): entro en el salto y escribo «\(r.thenCommand ?? "")» (la contraseña del destino sólo se sugiere)\u{1b}[0m\r\n"))
        host.passwords.onlySuggestDevices = true
        host.enter(r)
        return true
    }

    private func closed(_ connection: Int, _ code: Int32?) {
        guard let host else { return }
        // (sin las últimas líneas de la pantalla: podrían llevar algo tecleado con eco)
        DebugLog.log("pestaña", "«\(host.title)» #\(connection) termina (código \(code.map(String.init) ?? "?"))")
        // (ssh usa 255 para errores de conexión/autenticación: sólo un rechazo con host atribuible permite acusar
        // una credencial reciente. Un banner que parezca prompt no demuestra que el login haya terminado, así que no
        // confirma nada; pero tras llegar al prompt un corte —«Connection reset by …» en los primeros 150 s— no es un
        // rechazo de la contraseña que acaba de entrar: no se la culpa)
        if code == 255, !host.loggedIn {
            // (sólo lo último de la pantalla, y sólo si hay intentos recientes: un «Permission denied» de una orden o
            // un corte horas después, en un equipo cuyo prompt no se reconoce, no es de la contraseña)
            let rejected = Askpass.settleAfterExit(session: host.id, ledger: host.ledger) {
                Askpass.rejection(in: host.lines(from: max(launchRow, host.cursorRow - 12))
                    .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.suffix(6))
            }
            for r in rejected {
                host.say(L("\r\n\u{1b}[38;5;204m[NetDeck] La contraseña guardada «\(r.account)» no ha valido\u{1b}[0m"))
            }
        } else {
            _ = Askpass.takeAttempts(session: host.id)
        }
        host.say(L("\r\n\u{1b}[38;5;204m[NetDeck] Sesión cerrada\(code.map { L(" (código \($0))") } ?? "")\u{1b}[0m") + Self.hint)
    }
}
