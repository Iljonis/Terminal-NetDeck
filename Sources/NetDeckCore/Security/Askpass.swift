#if os(Windows)
import WinSDK
#else
import Darwin
#endif
import Foundation

/// El SSH_ASKPASS de la app: el mismo ejecutable con NETDECK_ASKPASS=1. ssh lo llama con la pregunta y lee la
/// respuesta, así que la contraseña de cada SESIÓN (y de sus saltos con -J) entra sola al abrirla, sin teclearla en el
/// terminal, como en cualquier cliente SSH:
///  · sólo la con nombre de ese perfil o la de su usuario@equipo, con usuario estricto;
///  · un intento: si ssh vuelve a preguntar, no valía → te la pide a ti (no se bloquea: el bloqueo de 15 min es sólo
///    de la por defecto escrita sola dentro de una sesión, `PasswordAutomation`);
///  · sin reservas ni esperas entre sesiones guardadas;
///  · cualquier otra pregunta (yes/no, passphrase, OTP…) te la hace a ti, en la pestaña;
///  · Esc cancela, y basta una vez: se cierra su ssh (`CallingSSH`), que si no seguiría con una contraseña vacía.
/// Lo que escribe en la pestaña empieza por «[NetDeck]»: el autocompletado de equipos no lo toma por una petición.
public enum Askpass {
    public static let flag = "NETDECK_ASKPASS"
    public static let marker = "[NetDeck]"

    static let questions = [Pattern(#"^(.+)'s password: ?$"#, ignoreCase: false),
                            Pattern(#"^\(([^ )]+@[^ )]+)\) ?[Pp]assword: ?$"#, ignoreCase: false)]
    static let git = Pattern(#"^(Username|Password) for '[^']*': ?$"#, ignoreCase: false)
    /// Lo que se contesta sin eco (no se ve ni queda en el historial de la pestaña ni en su registro). Sin distinguir
    /// mayúsculas: «Enter PASSCODE:» (SecurID) o «PASSWORD:» también; ante la duda, sin eco.
    static let secretQuestion = Pattern(#"assword|assphrase|asscode|ode|pin|otp|token|secret|response|challenge|clave|c[oó]digo"#)
    static let (red, cyan, green, yellow, reset) = ("\u{1b}[38;5;204m", "\u{1b}[38;5;51m", "\u{1b}[38;5;48m",
                                                     "\u{1b}[38;5;221m", "\u{1b}[0m")

    /// Sólo preguntar (sin escribir ninguna guardada): el explorador SFTP con la contraseña automática apagada.
    public static let manualFlag = "NETDECK_ASKPASS_MANUAL"

    #if os(Windows)
    public static let noOfferSaveFlag = "NETDECK_ASKPASS_NO_OFFER_SAVE"
    /// Sin pestaña (túneles, explorador SFTP): preguntar en una ventana. Su ssh tiene una consola que no se ve, pero
    /// `CONIN$` se abre igual: la pregunta se quedaría ahí esperando para siempre.
    public static let windowFlag = "NETDECK_ASKPASS_WINDOW"
    /// El idioma de la app: allí el askpass es otro ejecutable, no lee sus ajustes y hablaría el del sistema.
    static let languageFlag = "NETDECK_ASKPASS_LANGUAGE"
    #endif

    /// Variables para el proceso ssh de una pestaña. `manual`: no se prueba ninguna guardada, se pregunta siempre.
    /// `profile`: la sesión guardada; `route`: sus extremos exactos, también al conectar sin guardar. La predeterminada
    /// no va: el askpass no la usa (sólo el salto desde DENTRO de una sesión, en la app) y su nombre y usuario los
    /// vería todo lo que cuelga de ssh.
    public static func environment(executable: String, configPath: String?, session: UUID, manual: Bool = false,
                                   profile: String? = nil, route: ConnectionRoute? = nil) -> [String: String] {
        var env = ["SSH_ASKPASS": executable, "SSH_ASKPASS_REQUIRE": "force", flag: "1",
                   "NETDECK_SESSION": session.uuidString, connectionVariable: UUID().uuidString]
        if manual { env[manualFlag] = "1" }
        if let profile, !profile.isEmpty { env[profileVariable] = profile }
        if let route, let data = try? JSONEncoder().encode(route), let text = String(data: data, encoding: .utf8) {
            env[routeVariable] = text                         // (alias, usuarios y extremos; nunca secretos)
        }
        if let configPath { env["NETDECK_SSH_CONFIG"] = configPath }
        #if os(Windows)
        env[languageFlag] = Idioma.actual.rawValue
        #endif
        return env
    }

    /// Las contraseñas que el askpass ha dado a esa pestaña (para confirmarlas cuando llega al prompt).
    public static func takeGiven(session: UUID) -> [CredentialRef] { takeAttempts(session: session).compactMap(\.ref) }

    /// Un intento de entrar en `host`: con una guardada (`ref`) o escrita a mano sin guardar (nil).
    public struct Attempt: Equatable, Sendable {
        public var ref: CredentialRef?
        public var host: String?
        /// Esc en una pregunta (la contraseña, un OTP…): lo que venga después no es un rechazo de la contraseña.
        public var cancelled: Bool
        /// Una pregunta secreta manual posterior (OTP, passphrase…): su rechazo no demuestra que fallase la contraseña.
        public var manualFactor: Bool
        public init(ref: CredentialRef?, host: String?, cancelled: Bool = false, manualFactor: Bool = false) {
            self.ref = ref; self.host = host; self.cancelled = cancelled; self.manualFactor = manualFactor
        }
    }

    /// Los intentos de esa pestaña, en orden (y se olvidan).
    public static func takeAttempts(session: UUID) -> [Attempt] {
        takeAttempts(at: AppPaths.sessions.appendingPathComponent(session.uuidString))
    }

    static func takeAttempts(at url: URL) -> [Attempt] {
        defer { try? FileManager.default.removeItem(at: url) }
        return attempts(at: url)
    }

    private static func attempts(at url: URL) -> [Attempt] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.components(separatedBy: .newlines).compactMap(decodeAttempt)
    }

    /// ¿Lo último ha sido cancelar la contraseña o el código de un equipo? Entonces su ssh lo ha cerrado el askpass y no dice
    /// por qué ha acabado. (la frase de una clave no lleva equipo: ssh sigue sin ella). Se mira antes de saldar los intentos.
    static func cancelled(session: UUID) -> Bool {
        let last = attempts(at: AppPaths.sessions.appendingPathComponent(session.uuidString)).last
        return last?.cancelled == true && last?.host != nil
    }

    /// Lo que dice ssh al terminar sin entrar cuando no valía la contraseña, y de qué equipo, si lo dice
    /// («tu.usuario@core-01: Permission denied (…)»). `fromAddress`: es la dirección de la conexión («Connection
    /// closed by 192.0.2.10 port 22»), no el nombre con que preguntó (el HostName del prompt).
    public struct Rejection: Equatable, Sendable {
        public var host: String?
        public var fromAddress: Bool
        public init(host: String? = nil, fromAddress: Bool = false) { self.host = host; self.fromAddress = fromAddress }
    }

    /// ¿Dicen estas líneas (las últimas de la pantalla o el error de ssh) que no valía? «Permission denied», «Too many
    /// authentication failures», el equipo cortando la conexión a medio entrar… La última que lo diga manda; sin un
    /// equipo explícito se conserva el rechazo, pero no se culpa a la última contraseña (podría ser la del salto).
    public static func rejection(in lines: [String]) -> Rejection? {
        guard let line = lines.last(where: { PromptRule.authenticationFailed($0) || exitRejection.matches($0) }) else { return nil }
        if let host = rejectedAccount.group(2, in: line) { return Rejection(host: host) }
        // (tras -J ssh no sabe la dirección del destino: «UNKNOWN» no es ningún equipo)
        guard let address = rejectedConnection.group(1, in: line), address.lowercased() != "unknown" else { return Rejection() }
        return Rejection(host: address, fromAddress: true)
    }
    /// (un corte «by UNKNOWN port 65535» es el salto, que no llega al destino: su contraseña sí valía)
    static let exitRejection = Pattern(#"authentication failures?|connection (?:closed|reset) by (?!unknown\b)"#)
    static let rejectedAccount = Pattern(#"(?:^|\s)([^@\s]+)@(.+?): permission denied"#)
    static let rejectedConnection = Pattern(#"(?:received disconnect from|connection (?:closed|reset) by) ([^\s]+?)(?: port \d+|:\d+:|$)"#)

    /// Sin llegar a entrar y con un rechazo: no valían las dadas al equipo que nombra ssh; las de los otros (los saltos)
    /// sí entraron. Sin un equipo explícito no se sabe cuál falló. Nada si no hay rechazo o si la persona
    /// canceló o respondió a otro factor después (un OTP rechazado no demuestra que la contraseña no valga).
    /// Si nombra un equipo al que no se dio ninguna, nunca se confirma nada: con su dirección (el intento guarda el
    /// nombre del prompt) y todo dado a un solo equipo con una sola guardada, es ésa; con un nombre, es otro equipo
    /// (el destino con clave tras el salto) y la del salto no tiene la culpa.
    public static func attributeRejection(_ attempts: [Attempt], rejection: Rejection?) -> (confirmed: [CredentialRef], failed: [CredentialRef]) {
        guard let rejection, let host = rejection.host?.lowercased(), !host.isEmpty,
              let last = attempts.last, !last.cancelled, !last.manualFactor else { return ([], []) }
        let valid = attempts.filter { !$0.cancelled && !$0.manualFactor }
        // (salto y destino pueden compartir IP con distintos usuarios: un rechazo que sólo dice host no los distingue)
        let atHost = valid.filter { $0.host?.lowercased() == host }
        guard Set(atHost.map(\.ref)).count <= 1 else { return ([], []) }
        guard !atHost.isEmpty else {
            guard rejection.fromAddress, Set(valid.map { $0.host?.lowercased() }).count == 1,
                  Set(valid.map(\.ref)).count == 1, let ref = valid.first?.ref else { return ([], []) }
            return ([], [ref])
        }
        var confirmed: [CredentialRef] = [], failed: [CredentialRef] = []
        for a in attempts where !a.cancelled {
            guard let ref = a.ref else { continue }
            if (a.host?.lowercased() ?? "") == host {
                if !failed.contains(ref) { failed.append(ref) }
            } else if !confirmed.contains(ref) {
                confirmed.append(ref)
            }
        }
        confirmed.removeAll(where: failed.contains)
        return (confirmed, failed)
    }

    /// Una pestaña, un explorador o un túnel han terminado sin entrar: sus intentos, resueltos (`attributeRejection`).
    /// Las que han entrado se confirman; las que no, sólo se devuelven para decirlo (con «NumberOfPasswordPrompts 1» o
    /// un equipo que corta al primer fallo, ssh sale sin volver a preguntar). No se bloquean: son de la sesión. Sólo
    /// intentos recientes (`maxAge`: un rechazo mucho después no es de esa contraseña) y la pantalla sólo se mira si los
    /// hay. Devuelve las que no han valido.
    @discardableResult
    public static func settleAfterExit(session: UUID, ledger: CredentialLedger, maxAge: TimeInterval = 150, now: Date = Date(),
                                       directory: URL = AppPaths.sessions, rejection: () -> Rejection?) -> [CredentialRef] {
        let url = directory.appendingPathComponent(session.uuidString)
        let modified = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        let attempts = takeAttempts(at: url)
        guard !attempts.isEmpty, let modified, now.timeIntervalSince(modified) <= maxAge else { return [] }
        let (confirmed, failed) = attributeRejection(attempts, rejection: rejection())
        // (las de la sesión no se bloquean: sólo se dice cuál no ha valido; si la has guardado otra vez después de
        // darla, el rechazo era de la anterior y no se dice)
        confirmed.forEach(ledger.confirmDirect)
        let rejected = failed.filter { !ledger.wasReset($0, after: modified) }
        if !failed.isEmpty {
            DebugLog.log("askpass", "rechazada al terminar: \(failed.map(\.description).joined(separator: ", "))"
                         + (rejected.count < failed.count ? " (guardada otra vez después)" : ""))
        }
        return rejected
    }

    /// En la pestaña `session` ssh pregunta ya por `host`: las dadas antes a OTROS equipos de esa pestaña (los saltos)
    /// han entrado (ssh no pasa al siguiente sin haber entrado en el salto) → confirmadas, y las pestañas que esperaban
    /// siguen ya, sin esperar a todo el login del destino. Si la del salto no valiera, ssh volvería a preguntar por el
    /// mismo salto: ésa no se confirma aquí y se marca fallo como siempre. Devuelve las confirmadas.
    @discardableResult
    public static func confirmEarlier(session: String, host: String, ledger: CredentialLedger,
                                      directory: URL = AppPaths.sessions) -> [CredentialRef] {
        let url = directory.appendingPathComponent(session)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        var keep: [String] = [], done: [CredentialRef] = []
        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            if let g = decodeGiven(line), let h = g.host, h.caseInsensitiveCompare(host) != .orderedSame {
                ledger.confirmDirect(g.ref)
                done.append(g.ref)
            } else {
                keep.append(line)
            }
        }
        if !done.isEmpty {
            try? SafeFile.write(keep.map { $0 + "\n" }.joined(), to: url)
            DebugLog.log("askpass", "pregunta por \(host): confirmadas las de los saltos (\(done.map(\.description).joined(separator: ", ")))")
        }
        return done
    }

    /// `dialog`: sin terminal (SFTP, procesos sin pestaña), la app pregunta en una ventana.
    @MainActor
    public static func run(arguments: [String], environment env: [String: String],
                           dialog: (() -> AskpassUI?)? = nil) -> Int32 {
        let ssh = CallingSSH()
        let question = arguments.dropFirst().first ?? "", state = stateFile(environment: env)
        if skips(question, state: state) { return 1 }         // (antes de abrir ninguna ventana)
        #if os(Windows)
        if let language = env[languageFlag].flatMap(Idioma.init) { Idioma.actual = language }
        let ui: AskpassUI? = env[windowFlag] == "1" ? dialog?() : TTY()
        #else
        let ui: AskpassUI? = TTY() ?? dialog?()
        #endif
        guard let tty = ui else { return 1 }
        DebugLog.log("askpass", "pregunta «\(question)» (\(tty is TTY ? "en la pestaña" : "en una ventana"))")
        let manager = SessionManager()
        manager.load(from: env["NETDECK_SSH_CONFIG"].map { URL(fileURLWithPath: $0) } ?? SessionManager.defaultConfigURL)
        return respond(question: question, environment: env, manager: manager, store: KeychainStore(),
                       ledger: CredentialLedger.shared(), tty: tty, state: state, hangUp: { ssh.hangUp() })
    }

    /// Lo que no se pregunta: lo de git (no es nuestro) y, si ya has cancelado en este ssh, lo que vuelva a pedir para esa
    /// cuenta (sólo si no se ha podido cerrar: insiste hasta tres veces por método).
    static func skips(_ question: String, state: URL) -> Bool {
        if git.matches(question) { return true }
        guard let account = questions.lazy.compactMap({ $0.group(1, in: question) }).first ?? askedAccount.group(1, in: question),
              let last = try? String(contentsOf: state, encoding: .utf8) else { return false }
        return last.trimmed == encodeCancelled(host: account)
    }

    /// La misma decisión que usa el ayudante real, con sus límites de E/S inyectados (los tests no abren el Llavero ni
    /// un terminal). Sólo se leen las candidatas propias del extremo preguntado; nunca la predeterminada de equipos.
    @MainActor
    static func respond(question: String, environment env: [String: String], manager: SessionManager,
                        store: CredentialStore, ledger: CredentialLedger, tty: AskpassUI, state: URL,
                        directory: URL = AppPaths.sessions, reply: @escaping (String) -> Int32 = answer,
                        hangUp: () -> Void) -> Int32 {
        if skips(question, state: state) { return 1 }
        defer { if skips(question, state: state) { hangUp() } }      // (la acabas de cancelar, y ya está apuntado)
        // (el nombre del archivo de la pestaña: sólo un UUID, nada que se salga de la carpeta)
        let session = env["NETDECK_SESSION"].flatMap(UUID.init(uuidString:))?.uuidString
        guard let account = questions.lazy.compactMap({ $0.group(1, in: question) }).first,
              let at = account.lastIndex(of: "@") else {
            let secret = isSecret(question)
            // (si tras un OTP vuelve a pedir contraseña, no sabemos si rechazó ésta o el código)
            if secret { try? SafeFile.write("", to: state) }
            tty.say(question)                                  // yes/no, passphrase, OTP…: contesta la persona
            guard let a = tty.read(secret: secret) else {
                // (Esc en un OTP: si luego ssh dice «Permission denied», no es que la contraseña no valga. La frase de una
                // clave no dice la cuenta: ssh pasa a la contraseña, que sí se pregunta)
                note(encodeCancelled(host: askedAccount.group(2, in: question) ?? ""), session: session, directory: directory)
                if let account = askedAccount.group(1, in: question) { try? SafeFile.write(encodeCancelled(host: account), to: state) }
                return 1
            }
            if secret {
                note(hostField(askedAccount.group(2, in: question) ?? "") + "\t" + factorMark, session: session, directory: directory)
            }
            return reply(a)
        }
        let user = String(account[..<at]), host = String(account[account.index(after: at)...])
        let route = env[routeVariable].flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(ConnectionRoute.self, from: $0) }
            ?? env[profileVariable].flatMap(manager.profile(named:)).flatMap { try? manager.route(to: $0) }
        let scope = manager.initialCredentialScope(account: Endpoint(user: user, host: host), route: route)
        let ask = Asker(tty: tty, account: account, user: user, host: host, named: scope.named,
                        store: store, ledger: ledger, state: state, session: session, directory: directory, reply: reply,
                        profile: scope.stage?.profile,
                        others: manager.others(using: scope.named.map(CredentialRef.named) ?? .device(user, host), than: scope.stage),
                        sessionFile: manager.ownFile)

        if let session { confirmEarlier(session: session, host: host, ledger: ledger, directory: directory) }
        // ssh vuelve a preguntar enseguida: la que le dimos no valía → te la pide a ti (un solo intento por pregunta; no
        // se bloquea: eso es sólo de la por defecto escrita sola)
        if let used = ask.recentlyGiven() {
            tty.say(L("\(red)\(marker) la contraseña guardada «\(used.ref)» no ha funcionado en \(account): escríbela tú\(reset)\n"))
            return ask.user(failed: used.ref)
        }
        if ask.typedRecently() || env[manualFlag] == "1" { return ask.user(failed: nil) }
        let request = PasswordRequest(line: question, account: account)
        // (un Llavero que no contesta no es «no hay ninguna guardada»: se dice y te la pide)
        let (candidates, lookupFailed) = store.availability(scope.candidates)
        if lookupFailed {
            tty.say("\(yellow)\(marker) \(explain(.keychainUnavailable))\(reset)\n")
            return ask.user(failed: nil)
        }
        // (las de la sesión no se bloquean: un rechazo en otra pestaña no impide probarla aquí una vez)
        switch CredentialPolicy().decide(request, commandUser: nil, candidates: candidates, isBlocked: { _ in false }) {
        case .manual(let why):
            if why != .noCredential { tty.say("\(yellow)\(marker) \(explain(why))\(reset)\n") }
            return ask.user(failed: nil)
        case .inject(let ref):
            switch store.read(ref) {
            case .found(let pw):
                ask.given(ref)
                return reply(pw)
            case .missing: return ask.user(failed: ref)
            case .failed:
                tty.say("\(yellow)\(marker) \(explain(.keychainUnavailable))\(reset)\n")
                return ask.user(failed: nil)
            }
        }
    }

    public static func explain(_ why: ManualReason) -> String {
        switch why {
        case .changeOrConfirm: L("piden una contraseña nueva o repetida: escríbela tú")
        case .userMismatch(let u): L("ninguna guardada es de «\(u)»: escríbela tú")
        case .conflictingUsers(let c, let p): L("la orden dice «\(c)» y el prompt «\(p)»: escríbela tú")
        case .recentlyFailed(let r): L("«\(r)» falló hace poco: no se escribe sola (cuenta AD)")
        case .pendingAttempt(let r):
            L("otra autenticación con «\(r)» sigue pendiente; escríbela a mano o, si ya terminó, restablécela en Ajustes → Contraseñas → «Restablecer pendiente»")
        case .unknownUser: L("no se sabe qué usuario la pide: escríbela tú")
        case .noCredential: L("no hay ninguna guardada")
        case .keychainUnavailable:
            #if os(Windows)
            L("no se ha podido leer el Administrador de credenciales: escríbela tú")
            #else
            L("no se ha podido leer el Llavero (¿bloqueado?): escríbela tú")
            #endif
        }
    }

    // MARK: - estado

    /// La variable con el nombre de la sesión guardada de la pestaña.
    static let profileVariable = "NETDECK_PROFILE"
    static let routeVariable = "NETDECK_AUTH_ROUTE"
    /// Un UUID por conexión: el de la pestaña es el mismo al reconectar.
    static let connectionVariable = "NETDECK_CONNECTION"

    /// Lo que queda de pestañas que ya no están (la app se cerró sin resolver sus intentos, un explorador que se
    /// cortó): fuera pasado un día. Lleva cuentas y equipos, nunca contraseñas. Devuelve cuántos se han borrado.
    @discardableResult
    public static func purgeStale(in directory: URL = AppPaths.sessions, olderThan age: TimeInterval = 24 * 3600,
                                  now: Date = Date()) -> Int {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return 0 }
        var removed = 0
        for f in files where !f.lastPathComponent.hasPrefix("ndapp-askpass.") && !f.lastPathComponent.hasPrefix(".") {
            guard let m = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                  now.timeIntervalSince(m) > age, (try? fm.removeItem(at: f)) != nil else { continue }
            removed += 1
        }
        return removed
    }

    /// Un archivo por cada ssh (conexión y PID): qué contraseña guardada se le dio (si vuelve a preguntar, no valía) o que
    /// has cancelado. (el UUID evita heredarlo si el sistema reutiliza el PID de otra conexión recién cerrada)
    static func stateFile(environment env: [String: String]) -> URL {
        let dir = AppPaths.ensure(AppPaths.sessions)
        purgeStale(in: dir)
        purgeStates(in: dir)
        let id = (env[connectionVariable] ?? env["NETDECK_SESSION"]).flatMap(UUID.init(uuidString:))?.uuidString ?? "externa"
        #if os(Windows)
        return dir.appendingPathComponent("ndapp-askpass.\(id).\(_windowsGetppid())")
        #else
        return dir.appendingPathComponent("ndapp-askpass.\(id).\(getppid())")
        #endif
    }

    /// Fuera los de ssh que ya no están (pasados 10 min) y, aunque siga vivo, los de más de un día: el de un ssh vivo
    /// que repregunta tarde se queda, para no volver a darle la guardada que ya falló.
    static func purgeStates(in dir: URL, now: Date = Date(), alive: (pid_t) -> Bool = { pid in
        #if os(Windows)
        return ProcessAlive.isAlive(pid)
        #else
        return kill(pid, 0) == 0 || errno == EPERM
        #endif
    }) {
        guard let old = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for f in old where f.lastPathComponent.hasPrefix("ndapp-askpass.") {
            guard let m = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { continue }
            let age = now.timeIntervalSince(m)
            let pid = f.pathExtension.isEmpty ? nil : pid_t(f.pathExtension)
            if age > 24 * 3600 || (age > 600 && !(pid.map { $0 > 1 && alive($0) } ?? false)) {
                try? FileManager.default.removeItem(at: f)
            }
        }
    }

    static func encode(_ r: CredentialRef) -> String { "\(r.service.rawValue)\t\(r.account)" }

    /// Una línea del archivo de la pestaña: «@equipo\tservicio\tcuenta» (el equipo al que se dio; las de antes, sin él).
    /// (el equipo sale de la pregunta: sin tabuladores ni caracteres de control, que moverían los campos)
    static func encodeGiven(_ r: CredentialRef, host: String) -> String { "\(hostField(host))\t\(encode(r))" }

    /// Escrita a mano sin guardar en `host`.
    static func encodeManual(host: String) -> String { "\(hostField(host))\t\(manualMark)" }

    /// Cancelada en `host`.
    static func encodeCancelled(host: String) -> String { "\(hostField(host))\t\(cancelMark)" }

    static func hostField(_ host: String) -> String {
        "@" + host.filter { !$0.isNewline && $0 != "\t" && $0.asciiValue.map { $0 >= 32 && $0 != 127 } ?? true }
    }

    /// Escrita a mano sin guardarla: «@equipo\ta-mano» (cuenta como intento, pero no es ninguna guardada).
    static let manualMark = "a-mano"
    /// Esc en una pregunta: «@equipo\tcancelada».
    static let cancelMark = "cancelada"
    /// Un factor manual distinto de la contraseña (no se guarda la respuesta).
    static let factorMark = "factor-manual"

    /// Apunta en el archivo de la pestaña una línea más (sin pisar las de antes).
    static func note(_ line: String, session: String?, directory: URL = AppPaths.sessions) {
        guard let session else { return }
        let url = AppPaths.ensure(directory).appendingPathComponent(session)
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? SafeFile.write(old + line + "\n", to: url)
    }

    /// Sin eco: lo que parece secreto, salvo las de sí/no (la de la clave del equipo lleva su nombre, que puede casar).
    static func isSecret(_ question: String) -> Bool {
        !question.lowercased().contains("(yes/no") && secretQuestion.matches(question)
    }
    /// «(usuario@equipo) …»: la cuenta y su equipo.
    static let askedAccount = Pattern(#"^\(([^ )]+@([^ )]+))\)"#)

    static func decodeAttempt(_ s: String) -> Attempt? {
        if s.hasPrefix("@") {
            let (h, _, rest) = String(s.dropFirst()).partition("\t")
            if rest == manualMark { return Attempt(ref: nil, host: h.isEmpty ? nil : h) }
            if rest == cancelMark { return Attempt(ref: nil, host: h.isEmpty ? nil : h, cancelled: true) }
            if rest == factorMark { return Attempt(ref: nil, host: h.isEmpty ? nil : h, manualFactor: true) }
        }
        return decodeGiven(s).map { Attempt(ref: $0.ref, host: $0.host) }
    }

    static func decodeGiven(_ s: String) -> (ref: CredentialRef, host: String?)? {
        guard s.hasPrefix("@") else { return decode(s).map { ($0, nil) } }
        let (h, _, rest) = String(s.dropFirst()).partition("\t")
        return decode(rest).map { ($0, h.isEmpty ? nil : h) }
    }

    static func decode(_ s: String) -> CredentialRef? {
        let (svc, _, acct) = s.partition("\t")
        guard let service = CredentialRef.Service(rawValue: svc), !acct.isEmpty else { return nil }
        return CredentialRef(service: service, account: acct)
    }

    static func answer(_ s: String) -> Int32 {
        // (ssh puede haberse ido mientras se preguntaba: una tubería rota no tumba el askpass con un informe de fallo)
        do { try FileHandle.standardOutput.write(contentsOf: Data((s + "\n").utf8)) } catch { return 1 }
        return 0
    }

    /// Lo que se pregunta a la persona (en la pestaña) y lo que se apunta.
    struct Asker {
        let tty: AskpassUI
        let account: String, user: String, host: String
        let named: String?
        let store: CredentialStore
        let ledger: CredentialLedger
        let state: URL
        let session: String?
        var directory: URL = AppPaths.sessions
        var reply: (String) -> Int32 = Askpass.answer
        /// La sesión guardada que la pide y las demás que entran con la misma (`SessionManager.others`).
        var profile: SessionProfile?
        var others: [String] = []
        var sessionFile = SessionFile.defaultURL

        /// La que se dio a esta misma pregunta en este mismo ssh, y cuándo (la hora del archivo de estado). Sin límite
        /// de tiempo: el archivo es de este ssh (sesión y PID), y si repregunta tarde (un TACACS lento) tampoco valía.
        func recentlyGiven() -> (ref: CredentialRef, at: Date)? {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath: state.path),
                  let m = attrs[.modificationDate] as? Date,
                  let text = try? String(contentsOf: state, encoding: .utf8) else { return nil }
            guard let given = decodeGiven(text.trimmed), given.host == account else { return nil }
            return (given.ref, m)
        }

        /// La última respuesta a esta pregunta en este ssh la escribiste tú sin guardarla: si ssh vuelve a preguntar,
        /// tampoco valía y se te pregunta otra vez (no se prueba sola la guardada que ya falló en este ssh).
        func typedRecently() -> Bool {
            guard let text = try? String(contentsOf: state, encoding: .utf8) else { return false }
            return text.trimmed == encodeManual(host: account)
        }

        func given(_ ref: CredentialRef?) {
            try? SafeFile.write(ref.map { encodeGiven($0, host: account) } ?? encodeManual(host: account), to: state)
            guard let session else { return }
            // (también la escrita a mano sin guardar: así, si entra, no se confirma la guardada que falló antes)
            let line = ref.map { encodeGiven($0, host: host) } ?? encodeManual(host: host)
            let url = AppPaths.ensure(directory).appendingPathComponent(session)
            let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
            try? SafeFile.write(old + line + "\n", to: url)
        }

        /// Esc, «Cancelar» o Ctrl+C: apuntado en la pestaña y en el archivo de este ssh, que ya no te pregunta más (`skips`).
        func cancel() -> Int32 {
            tty.say(L("\(yellow)\(marker) cancelado\(reset)\n"))
            note(encodeCancelled(host: host), session: session, directory: directory)
            try? SafeFile.write(encodeCancelled(host: account), to: state)
            return 1
        }

        /// ¿Guardarla? Intro = sí. Si también es la de otras sesiones, cambiársela se pregunta aparte y ahí Intro = no: se queda
        /// sólo en ésta (`own`). nil: Ctrl+C.
        private func choose(_ typed: String, _ target: CredentialRef, afterFailure: Bool) -> (save: Bool, own: SessionProfile?)? {
            let prefix = afterFailure ? L("nueva ") : ""
            #if os(Windows)
            let saveAccount = L("¿Guardar la \(prefix)contraseña de \(account) en el Administrador de credenciales?")
            #else
            let saveAccount = L("¿Guardar la \(prefix)contraseña de \(account) en el Llavero?")
            #endif
            guard !others.isEmpty, let shared = SharedPassword(target, others: others, stored: store.read(target), typed: typed) else {
                let question = named.map { L("¿Guardarla como «\($0)»?") } ?? saveAccount
                return tty.yesNo(question + (store.contains(target) ? L(" (sustituye la guardada)") : ""), default: true).map { ($0, nil) }
            }
            guard let save = tty.yesNo(saveAccount, default: true) else { return nil }
            guard save else { return (false, nil) }
            let mine = profile.flatMap { SharedPassword.canOwn($0.name, in: sessionFile) ? $0 : nil }
            guard let all = tty.yesNo(mine.map { shared.question(orOnlyIn: $0.displayName) } ?? shared.question, default: false) else { return nil }
            return all ? (true, nil) : (mine != nil, mine)
        }

        /// Te la pide y te ofrece guardarla (Intro = sí). Ctrl+C en la pregunta de guardar cancela la autenticación.
        func user(failed: CredentialRef?) -> Int32 {
            tty.say(L("\(cyan)\(marker) Esc = cancelar\(reset)\n\(marker) \(account)'s password: "))
            // (vacía —un Intro de más—: se vuelve a pedir; mandarla sería un fallo más en la cuenta, y guardarla
            // sustituiría la buena)
            var typed = tty.read(secret: true)
            for _ in 0..<2 where typed?.isEmpty == true {
                tty.say(L("\(yellow)\(marker) está vacía: escríbela o pulsa Esc para cancelar\(reset)\n\(marker) \(account)'s password: "))
                typed = tty.read(secret: true)
            }
            guard let pw = typed, !pw.isEmpty else { return cancel() }
            #if os(Windows)
            if ProcessInfo.processInfo.environment[noOfferSaveFlag] == "1" {
                given(nil)
                return reply(pw)
            }
            #endif
            // (Intro = sí: la respuesta es una pulsación nueva, el TTY descarta lo que quedara de antes)
            let target = named.map(CredentialRef.named) ?? .device(user, host)
            guard let (save, own) = choose(pw, target, afterFailure: failed != nil) else {
                DebugLog.log("askpass", "guardar: cancelado con Ctrl+C (\(target))")
                return cancel()
            }
            DebugLog.log("askpass", "guardar=\(save ? "sí" : "no") (\(target))\(own.map { ", sólo en «\($0.name)»" } ?? "")")
            var saved: CredentialRef?
            if save {
                do {
                    let ref = try own.map {
                        try SharedPassword(ref: target, others: others).give(pw, user: user, to: $0.name, store: store, in: sessionFile)
                    } ?? target
                    if own == nil { try store.save(pw, for: target) }
                    ledger.reset(ref)
                    saved = ref
                    tty.say(own.map { L("\(green)\(marker) guardada ✓ sólo para «\($0.displayName)», como «\(ref.account)»\(reset)\n") }
                        ?? L("\(green)\(marker) guardada ✓\(reset)\n"))
                    if tty.reportsSaved { noteSaved(ref, ok: true, session: session, directory: directory) }
                } catch {
                    // (nunca la salida de security en la pestaña: podría llevar la orden con la contraseña)
                    ErrorLog.warning("askpass", "no se ha podido guardar «\(target)» en el Llavero")
                    #if os(Windows)
                    let refused = L("\(red)\(marker) no guardada: el Administrador de credenciales no la ha aceptado\(reset)\n")
                    #else
                    let refused = L("\(red)\(marker) no guardada: el Llavero no la ha aceptado\(reset)\n")
                    #endif
                    tty.say(own.map { "\(red)\(marker) \(SharedPassword.failure($0.displayName))\(reset)\n" } ?? refused)
                    if tty.reportsSaved { noteSaved(target, ok: false, session: session, directory: directory) }
                }
            } else {
                tty.say(L("\(marker) no guardada\n"))
            }
            given(saved)
            return reply(pw)
        }
    }
}

extension Askpass {
    /// Sin pestaña (SFTP): si se ha guardado lo dice la app (`takeSaved`), no otra ventana que pararía a ssh.
    /// «<sesión>.guardado»: una línea «ok|fallo\tservicio\tcuenta» por intento; nunca la contraseña.
    static func noteSaved(_ ref: CredentialRef, ok: Bool, session: String?, directory: URL = AppPaths.sessions) {
        guard let session else { return }
        let url = AppPaths.ensure(directory).appendingPathComponent(session + ".guardado")
        let old = (try? SafeFile.read(url)) ?? nil
        try? SafeFile.write((old ?? "") + (ok ? "ok" : "fallo") + "\t" + encode(ref) + "\n", to: url)
    }

    /// Lo que ha guardado (o no) el askpass de esa conexión; se borra al leerlo.
    public static func takeSaved(session: UUID, directory: URL = AppPaths.sessions) -> [(ref: CredentialRef, ok: Bool)] {
        let url = directory.appendingPathComponent(session.uuidString + ".guardado")
        guard let text = (try? SafeFile.read(url)) ?? nil else { return [] }
        try? FileManager.default.removeItem(at: url)
        return text.components(separatedBy: "\n").compactMap { line in
            let (mark, _, rest) = line.partition("\t")
            guard mark == "ok" || mark == "fallo", let ref = decode(rest) else { return nil }
            return (ref, mark == "ok")
        }
    }

    /// Lo que dice el askpass, para enseñarlo en una ventana: sin los colores de la pestaña ni espacios alrededor.
    public static func plain(_ s: String) -> String {
        s.replacingOccurrences(of: #"\x1b\[[0-9;]*m"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Lo que ha guardado (o no) el askpass de la ventana, en un solo aviso (él no puede esperar a un clic); nil si nada.
    public static func savedMessage(session: UUID) -> String? {
        let lines = takeSaved(session: session).map {
            $0.ok ? L("🔑 Guardada en el Llavero: «\($0.ref.account)»") : L("🔑 No se ha podido guardar en el Llavero «\($0.ref.account)»")
        }
        return lines.isEmpty ? nil : lines.joined(separator: " · ")
    }
}

/// Dónde pregunta el askpass: la pestaña (/dev/tty) o una ventana de la app.
public protocol AskpassUI: AnyObject {
    /// Sin pestaña donde decirlo: el resultado de guardarla se apunta para que lo diga la app (`Askpass.takeSaved`).
    var reportsSaved: Bool { get }
    func say(_ s: String)
    /// Una línea; nil = Esc, Ctrl+C o la pestaña cerrada.
    func read(secret: Bool) -> String?
    /// Sí o no (Esc = no); nil = Ctrl+C: se cancela la autenticación.
    func yesNo(_ question: String, default d: Bool) -> Bool?
}

public extension AskpassUI {
    var reportsSaved: Bool { false }
}

/// Cómo acaba la lectura de una línea en la pestaña.
enum TTYLine: Equatable {
    case line(String), escape, interrupt, closed

    /// Las teclas de una línea (aparte del terminal, para probarlo). `next(nil)` espera lo que haga falta y
    /// `next(n)`, como mucho n décimas; `unread` devuelve un byte que es de la pregunta siguiente. Intro también es el
    /// del teclado numérico («ESC O M») y ⌥+Intro («ESC ⏎»); un CR+LF pegado es un solo Intro. Las flechas y F1…
    /// («ESC [ …» / «ESC O x») se ignoran enteras; Esc sola cancela.
    /// `skipLeadingLF`: lo anterior acabó en CR; un LF que llega tarde es su otra mitad, no una respuesta.
    static func read(secret: Bool, skipLeadingLF: Bool = false, next: (UInt8?) -> UInt8?, unread: (UInt8) -> Void,
                     echo: (String) -> Void) -> TTYLine {
        var data: [UInt8] = []
        var skipLF = skipLeadingLF
        func done(_ b: UInt8) -> TTYLine {
            if b == 13, let n = next(0), n != 10 { unread(n) }
            return .line(String(decoding: data, as: UTF8.self))
        }
        while true {
            guard let b = next(nil) else { return .closed }      // (la pestaña se ha cerrado: no lo tecleado a medias)
            if skipLF { skipLF = false; if b == 10 { continue } }
            switch b {
            case 10, 13:
                return done(b)
            case 0x03:
                return .interrupt
            case 0x1B:
                guard let n1 = next(1) else { return .escape }
                if n1 == 13 || n1 == 10 { return done(n1) }
                if n1 == UInt8(ascii: "O") {
                    if let n2 = next(1), n2 == UInt8(ascii: "M") { return done(13) }
                } else if n1 == UInt8(ascii: "[") {
                    while let c = next(1), !(0x40...0x7E).contains(c) {}
                } else {
                    return .escape
                }
            case 0x7F, 0x08:
                if !data.isEmpty {
                    while let last = data.last, last & 0xC0 == 0x80 { data.removeLast() }
                    data.removeLast()
                    if !secret { echo("\u{8} \u{8}") }
                }
            case 0x15:
                if !secret { echo(String(repeating: "\u{8} \u{8}", count: String(decoding: data, as: UTF8.self).count)) }
                data = []
            default:
                if b >= 0x20 {
                    data.append(b)
                    if !secret { echo(String(decoding: [b], as: UTF8.self)) }
                }
            }
        }
    }

    /// Lo que siga llegando del pegado (la cola de un CR+LF partido, un CR repetido): se tira hasta que haya `tenths`
    /// décimas sin nada (como mucho `limit` bytes). Devuelve cuántos.
    @discardableResult
    static func drain(within tenths: UInt8 = 3, limit: Int = 4096, next: (UInt8?) -> UInt8?) -> Int {
        var n = 0
        while n < limit, next(tenths) != nil { n += 1 }
        return n
    }
}

#if !os(Windows)
/// La pestaña de la sesión (/dev/tty), no la salida que lee ssh.
final class TTY: AskpassUI {
    let fd: Int32
    /// Lo leído de más (lo que se escribe deprisa tras el Intro es para la pregunta siguiente).
    private var pending: [UInt8] = []

    init?() {
        fd = open("/dev/tty", O_RDWR | O_NOCTTY)
        if fd < 0 { return nil }
    }

    deinit { close(fd) }

    func say(_ s: String) {
        let d = Array(s.utf8)
        _ = d.withUnsafeBytes { write(fd, $0.baseAddress, $0.count) }
    }

    /// Cómo acabó la última lectura (Ctrl+C o la pestaña cerrada cancelan la autenticación; Esc sólo dice «no»).
    private var last = TTYLine.closed
    /// El último byte leído (un CR: un LF que llegue tarde es su otra mitad).
    private var lastByte: UInt8?

    /// Una línea; nil = Esc o Ctrl+C. Tecla a tecla (para ver la Esc sin esperar al Intro): `TTYLine`.
    func read(secret: Bool) -> String? { readLine(secret: secret, fresh: false) }

    /// `fresh`: la respuesta tiene que ser una pulsación nueva; antes se tira lo que quede del pegado.
    private func readLine(secret: Bool, fresh: Bool) -> String? {
        var old = termios()
        tcgetattr(fd, &old)
        var raw = old
        raw.c_lflag &= ~tcflag_t(ECHO | ICANON)
        withUnsafeMutableBytes(of: &raw.c_cc) { cc in
            cc[Int(VMIN)] = 1
            cc[Int(VTIME)] = 0
        }
        tcsetattr(fd, TCSANOW, &raw)
        defer {
            tcsetattr(fd, TCSANOW, &old)
            if secret { say("\n") }
        }
        func next(_ tenths: UInt8?) -> UInt8? {        // nil = esperar lo que haga falta
            let b = rawNext(tenths)
            if let b { lastByte = b }
            return b
        }
        var skipLF = false
        if fresh {
            pending = []
            TTYLine.drain { byte(within: $0 ?? 3) }
            tcflush(fd, TCIFLUSH)
            skipLF = lastByte == 13
        }
        last = TTYLine.read(secret: secret, skipLeadingLF: skipLF, next: next, unread: { pending.insert($0, at: 0) }, echo: say)
        if case .line(let s) = last { return s }
        return nil
    }

    private func rawNext(_ tenths: UInt8?) -> UInt8? {
        if !pending.isEmpty { return pending.removeFirst() }
        if let tenths { return byte(within: tenths) }
        var buf = [UInt8](repeating: 0, count: 256)
        let n = Darwin.read(fd, &buf, buf.count)
        guard n > 0 else { return nil }
        pending = Array(buf[1..<n])
        return buf[0]
    }

    func yesNo(_ question: String, default d: Bool) -> Bool? {
        say(L("\(Askpass.cyan)\(Askpass.marker) \(question) \(d ? L("[S/n]") : L("[s/N]")) (Esc = no)\(Askpass.reset) "))
        // (la respuesta tiene que ser una pulsación nueva: lo pegado o tecleado de más antes no contesta solo)
        guard let r = readLine(secret: false, fresh: true)?.trimmed.lowercased() else {
            say("\n")
            return last == .escape ? false : nil
        }
        say("\n")
        return r.isEmpty ? d : ["s", "si", "sí", "y", "yes"].contains(r)
    }

    /// Un byte si llega en `tenths` décimas de segundo (poll() no sirve con /dev/tty en macOS).
    private func byte(within tenths: UInt8) -> UInt8? {
        var t = termios()
        tcgetattr(fd, &t)
        var timed = t
        withUnsafeMutableBytes(of: &timed.c_cc) { cc in
            cc[Int(VMIN)] = 0
            cc[Int(VTIME)] = tenths
        }
        tcsetattr(fd, TCSANOW, &timed)
        defer { tcsetattr(fd, TCSANOW, &t) }
        var b: UInt8 = 0
        return Darwin.read(fd, &b, 1) == 1 ? b : nil
    }
}
#else
final class TTY: AskpassUI {
    private static let genericRW:    DWORD = 0xC000_0000   // GENERIC_READ | GENERIC_WRITE
    private static let shareRW:      DWORD = 0x0000_0003   // FILE_SHARE_READ | FILE_SHARE_WRITE
    private static let openExisting: DWORD = 3             // OPEN_EXISTING

    private let hIn:  HANDLE
    private let hOut: HANDLE
    private var lastWasEsc = false

    init?() {
        let hI = "CONIN$".withCString(encodedAs: UTF16.self) {
            CreateFileW($0, TTY.genericRW, TTY.shareRW, nil, TTY.openExisting, 0, nil)
        }
        guard let hI, hI != INVALID_HANDLE_VALUE else { return nil }
        let hO = "CONOUT$".withCString(encodedAs: UTF16.self) {
            CreateFileW($0, TTY.genericRW, TTY.shareRW, nil, TTY.openExisting, 0, nil)
        }
        guard let hO, hO != INVALID_HANDLE_VALUE else { CloseHandle(hI); return nil }
        hIn = hI; hOut = hO
    }

    deinit { CloseHandle(hIn); CloseHandle(hOut) }

    func say(_ s: String) {
        let u16 = Array(s.utf16)
        u16.withUnsafeBufferPointer {
            var n: DWORD = 0
            WriteConsoleW(hOut, $0.baseAddress, DWORD($0.count), &n, nil)
        }
    }

    func read(secret: Bool) -> String? { readLine(secret: secret, flush: false) }

    private func readLine(secret: Bool, flush: Bool) -> String? {
        var old: DWORD = 0
        guard GetConsoleMode(hIn, &old) else { return nil }
        SetConsoleMode(hIn, 0)                  // carácter a carácter, sin eco, sin señales
        if flush { FlushConsoleInputBuffer(hIn) }
        defer { SetConsoleMode(hIn, old); if secret { say("\n") } }
        var chars: [WCHAR] = []
        lastWasEsc = false
        while true {
            var wch: WCHAR = 0
            var n: DWORD = 0
            guard ReadConsoleW(hIn, &wch, 1, &n, nil), n == 1 else { return nil }
            switch wch {
            case 13, 10:    // CR / LF → fin de línea
                return String(decoding: chars, as: UTF16.self)
            case 3:         // Ctrl+C → cancelar
                return nil
            case 27:        // Esc
                lastWasEsc = true; return nil
            case 8, 0x7F:   // Retroceso / Supr
                if !chars.isEmpty {
                    if chars.count >= 2, chars.last! & 0xFC00 == 0xDC00 { chars.removeLast() }
                    chars.removeLast()
                    if !secret { say("\u{8} \u{8}") }
                }
            case 21:        // Ctrl+U – borrar la línea
                let count = String(decoding: chars, as: UTF16.self).count
                if !secret { say(String(repeating: "\u{8} \u{8}", count: count)) }
                chars = []
            default:
                if wch >= 0x20 {
                    chars.append(wch)
                    if !secret { say(String(decoding: [wch], as: UTF16.self)) }
                }
            }
        }
    }

    func yesNo(_ question: String, default d: Bool) -> Bool? {
        say("\(Askpass.cyan)\(Askpass.marker) \(question) \(d ? L("[S/n]") : L("[s/N]")) (Esc = no)\(Askpass.reset) ")
        guard let r = readLine(secret: false, flush: true)?.trimmingCharacters(in: .whitespaces).lowercased() else {
            say("\n")
            return lastWasEsc ? false : nil
        }
        say("\n")
        return r.isEmpty ? d : ["s", "si", "sí", "y", "yes"].contains(r)
    }
}
#endif
