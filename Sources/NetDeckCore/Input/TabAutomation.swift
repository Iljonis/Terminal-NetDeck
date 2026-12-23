import Foundation
import Observation

/// La ventana, vista por `TabAutomation`: sus pestañas, lo que hay guardado y lo que se le pide que enseñe o pregunte.
@MainActor
public protocol AutomationWindow: AnyObject {
    /// Las pestañas, en el orden de la barra, y la elegida.
    var openTabs: [any ConnectionHost] { get }
    var activeTab: (any ConnectionHost)? { get }
    /// Dónde escribe MultiExec: los paneles de la vista dividida (si se ve) o todas; sin las excluidas ni las cerradas.
    var multiExecTabs: [any ConnectionHost] { get }
    var multiExecOn: Bool { get }
    /// Lo último que ha pasado (`StatusNotice.isImportant`: sale también como aviso).
    var status: String { get set }

    var sessions: SessionManager { get }
    var buttons: ButtonFile { get }
    var macros: MacroLibrary { get }
    var store: CredentialStore { get }
    var policy: CredentialPolicy { get }
    var ledger: CredentialLedger { get }
    /// El modo de las contraseñas de los equipos (Ajustes → Contraseñas).
    var devicePasswordMode: PasswordAutomation.Mode { get }
    /// ¿Está en el Llavero? Sin haberlo podido listar, sí: si falta, lo dirá al ir a escribirla.
    func mayHaveCredential(_ name: String) -> Bool

    /// Sigue en su ventana: tras una pregunta puede haberse cerrado.
    func isOpen(_ tab: any ConnectionHost) -> Bool
    /// Sí/no sobre la ventana. `dangerous`: ni Intro ni Esc la aceptan.
    func confirm(_ title: String, _ message: String, ok: String, dangerous: Bool) async -> Bool
    /// El aviso de contraseña de la pestaña (nil, fuera).
    func setNotice(_ event: PasswordAutomation.Event?, in tab: any ConnectionHost)
    func activate(_ tab: any ConnectionHost)
    /// El teclado, a su terminal (nil: el de la elegida).
    func focus(_ tab: (any ConnectionHost)?)
    func openTab(_ route: ConnectionRoute) -> (any ConnectionHost)?
    /// Conexión rápida: una sesión o usuario@equipo.
    func connect(to text: String)
    /// Los huecos de un botón, para rellenarlos y volver a `TabAutomation.run` con ellos (y con el mismo `only`).
    func fill(_ button: CommandButton, only: (any ConnectionHost)?)
    /// Las macros, con lo recién grabado (`TabAutomation.macroDraft`), si no hay otra cosa abierta.
    func showMacroDraft()
    /// Las de una lista, juntas en la vista dividida; `stuck` (las que no han entrado), fuera de MultiExec.
    func showTogether(_ tabs: [any ConnectionHost], stuck: [any ConnectionHost])
}

/// Lo que se revisa antes de pegar.
public struct PendingPaste: Equatable, Sendable {
    public let text: String
    /// Sus líneas y las peligrosas, miradas antes de enseñarlo (no se puede aceptar antes de ver el ⚠).
    public let review: PasteReview
    public let tab: UUID
    public let tabTitle: String
    /// A cuántas pestañas va (1 = ésta; más, con MultiExec).
    public private(set) var tabs: Int
    /// Ha cambiado a cuántas pestañas va desde que se abrió: «Pegar» no pegó y se avisa.
    public private(set) var moved = false

    @MainActor init(text: String, review: PasteReview, tab: any ConnectionHost, tabs: Int) {
        self.text = text
        self.review = review
        self.tab = tab.id
        tabTitle = tab.place.title(tab.route)
        self.tabs = tabs
    }

    /// Ahora va a `n` pestañas; false si son las de antes.
    mutating func moves(to n: Int) -> Bool {
        guard n != tabs else { return false }
        tabs = n
        moved = true
        return true
    }
}

/// Lo que la app escribe en las pestañas de una ventana, igual en las dos apps: el teclado con MultiExec, el pegado, las
/// macros (y grabarlas), los botones, las listas de equipos y las contraseñas elegidas a mano. La ventana
/// (`AutomationWindow`) sólo pinta y pregunta.
@MainActor @Observable
public final class TabAutomation {
    @ObservationIgnored private weak var window: (any AutomationWindow)?
    @ObservationIgnored public let multiExec = MultiExecGroup()
    /// Lo que afecta a varias pestañas (pegado a todas, listas): Esc en cualquiera lo corta.
    @ObservationIgnored public let sharedGate = AutomationGate()
    /// Las pestañas en las que escribe una secuencia: lo tecleado no se mezcla con sus líneas.
    @ObservationIgnored private let reservations = AutomationReservation()

    /// Pestaña en la que se graba una macro.
    public private(set) var recording: UUID?
    @ObservationIgnored private var recorder: MacroRecorder?
    /// Lo recién grabado, para el editor.
    public var macroDraft: Macro?
    /// Hay una macro reproduciéndose (el botón ■ la para).
    public private(set) var macroRunning = false
    /// La pestaña desde la que se está preguntando por un Intro de MultiExec con una orden peligrosa.
    @ObservationIgnored public private(set) var confirmingEnter: UUID?
    /// Las esperas de una lista de equipos (las pruebas ponen las suyas).
    @ObservationIgnored var listPace = JumpBatchRunner.Settings()
    /// Las que ha abierto una lista y aún no están en su equipo: en el prompt del salto, lo de MultiExec se ejecutaría en él.
    @ObservationIgnored private var onTheWay: Set<UUID> = []
    /// Pestañas con un botón de login en marcha.
    @ObservationIgnored private var loginsRunning: Set<UUID> = []

    private static var reservedText: String { L("⏳ La pestaña ya tiene una secuencia en marcha; pulsa Esc para cortarla") }

    public init(_ window: any AutomationWindow) {
        self.window = window
        // MultiExec: pide un secreto o aún no ha llegado a su primer prompt (lo tecleado iría al askpass como contraseña)
        multiExec.awaitingAuth = { [weak self] io in
            SecretPrompt.asks(io.cursorLine) || (io as? any ConnectionHost).map {
                !$0.exited && (!$0.loggedIn || self?.onTheWay.contains($0.id) == true)
            } == true
        }
        multiExec.canReceiveKeystrokes = { [reservations] io in
            (io as? any ConnectionHost).map { !reservations.contains($0.id) } ?? false
        }
    }

    // MARK: - el teclado

    /// Lo que teclea (o pega: `pasting`) el usuario en `s`. true = ya atendido; false = va sólo a su pestaña.
    public func typed(_ bytes: [UInt8], in s: any ConnectionHost, pasting: Bool = false) -> Bool {
        guard let window else { return false }
        // (si el usuario empieza a contestar durante la lectura automática, ésta ya no puede mezclar su secreto)
        if AbortKey.isAbort(bytes) || (s.passwords.offer != nil || s.gate.isBusy) && SecretPrompt.asks(s.cursorLine) {
            s.cancelPasswordContext()
        }
        if AbortKey.isAbort(bytes), s.gate.isBusy || sharedGate.isBusy {
            s.gate.abortAll()
            sharedGate.abortAll()
            window.status = L("⎋ Cancelado: no se envía nada más")
            if !bytes.contains(AbortKey.ctrlC) { return true }        // (Ctrl+C sí llega al equipo)
        }
        // Mientras se pega, lo tecleado no se mezcla con las líneas que se envían (sólo en el pegado: esperando un
        // salto puede tocar escribir una contraseña a mano).
        if reservations.contains(s.id) {
            window.status = L("⏳ Enviando… Esc para cortar (lo que tecleas no se envía)")
            return true
        }
        if let k = FunctionKey.name(bytes), let b = window.buttons.button(forKey: k) {      // F5, Mayús+F6…
            DebugLog.log("botones", "\(k) → «\(b.name)»")
            let mine = window.openTabs.contains { $0 === s }
            if mine { window.activate(s) }                            // (el panel donde se pulsa)
            run(b, only: mine ? nil : s)
            return true
        }
        // (un bloque que acaba en Intro también, salvo el de un pegado: ése lo mira su revisión, o el usuario la ha
        // apagado y es su criterio)
        if window.multiExecOn, bytes.count == 1 || bytes == [13, 10] || !pasting, let d = multiExec.dangerousEnter(bytes, from: s) {
            confirmEnter(d.command, tabs: d.tabs, bytes: bytes, from: s)
            return true                                               // (el Intro, sólo si se confirma)
        }
        return spread(bytes, from: s)
    }

    /// Lo tecleado, a la macro que se graba y a las pestañas de MultiExec (true: ya ha ido, también a la suya).
    @discardableResult
    private func spread(_ bytes: [UInt8], from s: any ConnectionHost) -> Bool {
        if recording == s.id { recorder?.feed(bytes, from: s) }      // (sólo lo tecleado; nunca lo que escribe la app)
        guard let window, window.multiExecOn else { return false }
        let sent = multiExec.broadcast(bytes, from: s)
        if sent, bytes.contains(13) {
            DebugLog.log("multiexec", "Intro desde «\(s.title)» → \(window.multiExecTabs.map(\.title).joined(separator: ", "))")
        }
        return sent
    }

    /// MultiExec: Intro en una orden peligrosa que iría a varias pestañas (`MultiExecGroup.dangerousEnter`). Se pregunta
    /// con la orden (sin sus secretos, `SecretMask`) y a cuántas va (Intro no confirma: el botón es destructivo); si se
    /// cancela, el Intro no sale y la línea sigue escrita (un bloque que acababa en Intro, entero fuera).
    private func confirmEnter(_ command: String, tabs n: Int, bytes: [UInt8], from s: any ConnectionHost) {
        guard let window else { return }
        confirmingEnter = s.id
        let cmd = SecretMask.masked(command)
        let enter = bytes == [13] || bytes == [10] || bytes == [13, 10]      // (si no, un bloque: no se queda escrito)
        DebugLog.log("multiexec", "Intro con una orden peligrosa desde «\(s.title)» a \(n) pestañas: se pregunta")
        Task {
            let ok = await window.confirm(L("¿Enviar «\(cmd)» a \(n) pestañas a la vez?"),
                                          L("Es una orden peligrosa y MultiExec la escribe en todas las pestañas en las que estás tecleando."),
                                          ok: L("Enviar a todas"), dangerous: true)
            confirmingEnter = nil
            window.focus(s)
            guard ok else {
                window.status = enter ? L("⎋ «\(cmd)» no se ha enviado: sigue escrita (bórrala, o vuelve a pulsar Intro para confirmarla)")
                                      : L("⎋ «\(cmd)» no se ha enviado")
                return
            }
            // (puede haber cambiado mientras: sin MultiExec o con la pestaña cerrada no se envía a nadie)
            guard window.multiExecOn, window.isOpen(s), !s.exited else { return }
            spread(bytes, from: s)
        }
    }

    // MARK: - parar

    /// Corta lo automático de la ventana (⌘. y ■).
    public func abortAll() {
        sharedGate.abortAll()
        window?.openTabs.forEach { $0.gate.abortAll(); $0.cancelPasswordContext() }
    }

    /// Por qué no se puede sacar `s` de esta ventana ahora (nil: se puede). Grabando una macro en ella o con una
    /// secuencia en marcha (pegado, macro, lista), no: lo que se le está escribiendo es de esta ventana.
    public func moveBlocker(_ s: any ConnectionHost) -> String? {
        if recording == s.id { return L("✗ Para la grabación de la macro antes de mover la pestaña") }
        guard reservations.contains(s.id) || s.gate.isBusy || sharedGate.isBusy else { return nil }
        return L("⏳ Hay una secuencia en marcha: Esc para cortarla antes de mover la pestaña")
    }

    /// Las pestañas de MultiExec, al día (al abrir, cerrar, excluir, dividir o encenderlo).
    public func syncMultiExec() {
        guard let window else { return }
        multiExec.isActive = window.multiExecOn
        let targets = Set(window.multiExecTabs.map(\.id))
        for t in window.openTabs {
            if targets.contains(t.id) { multiExec.join(t) } else { multiExec.leave(t) }
        }
    }

    // MARK: - contraseñas elegidas a mano

    /// La del Llavero en el «Password:» de `s` (menú 🔑 y botones).
    public func typePassword(_ ref: CredentialRef, in s: any ConnectionHost) {
        Task { [weak window] in
            let result = await s.passwords.typeManually(ref, into: s)
            if result == .typed { window?.setNotice(nil, in: s) }
            if let text = result.manualStatus(ref, in: s.title) { window?.status = text }
        }
    }

    /// Una de las que propone el aviso de la pestaña.
    public func choosePassword(_ ref: CredentialRef, offer: PasswordAutomation.Offer, in s: any ConnectionHost) {
        Task { [weak window] in
            guard let window, window.isOpen(s), !s.exited else { return }
            // (ocupada mientras se lee el Llavero: no se pasa a otra ventana a medias y el aviso sale en la suya)
            let sw = s.gate.begin()
            defer { s.gate.end(sw) }
            let result = await s.passwords.choose(ref, offer: offer.id, into: s)
            if result == .typed { window.setNotice(nil, in: s) }
            if let text = result.chosenStatus(ref) { window.status = text }
        }
    }

    /// La manda al terminal aunque ahí no se reconozca «Password:» (prompts raros). Se confirma la primera vez en cada
    /// pestaña (el bloqueo de la por defecto no cuenta: la eliges tú). Nunca se registra.
    public func typePasswordAnyway(_ ref: CredentialRef, in s: any ConnectionHost, pressReturn: Bool) {
        Task { [weak window] in
            guard let window else { return }
            if !s.anywayConfirmed {
                guard await window.confirm(L("¿Escribir «\(ref.account)» en «\(s.title)»?"),
                                           L("Va como texto al terminal aunque no pidan contraseña: si no es un prompt de contraseña, se verá en pantalla (y puede quedar en el historial del equipo)."),
                                           ok: L("Escribir"), dangerous: false) else { return }
                s.anywayConfirmed = true
            }
            // (tras el aviso la pestaña puede haberse cerrado: nada se escribe en una que ya no está)
            guard window.isOpen(s), !s.exited else { return }
            switch await s.passwords.typeAnyway(ref, into: s, pressReturn: pressReturn) {
            case .typed: window.setNotice(nil, in: s); window.status = L("🔑 «\(ref)» escrita en \(s.title)")
            case .notAsked, .busy, .pending: break
            case .missing: window.status = L("🔑 «\(ref)» no está en el Llavero")
            }
        }
    }

    // MARK: - pegar

    /// A cuántas pestañas iría ahora lo pegado en `s`.
    private func reach(_ s: any ConnectionHost) -> Int { window?.multiExecOn == true ? multiExec.reach(from: s) : 1 }

    /// Lo que hay que revisar antes de pegar `text` en `s` (`PasteReview`); nil, se pega como siempre. Si la pestaña pide
    /// un secreto, no: lo pegado es la contraseña y no se enseña.
    public func review(_ text: String, in s: any ConnectionHost, enabled: Bool, threshold: Int) -> PendingPaste? {
        // (con una secuencia en marcha, lo descarta `typed` como siempre)
        guard !reservations.contains(s.id), !s.exited else { return nil }
        let secret = SecretPrompt.asks(s.cursorLine) || (window?.multiExecOn == true && multiExec.awaitingAuth(s))
        guard let r = PasteReview.review(text, enabled: enabled, threshold: threshold, secretPrompt: secret) else { return nil }
        let p = PendingPaste(text: text, review: r, tab: s, tabs: reach(s))
        DebugLog.log("pegar", "revisión antes de pegar en «\(s.title)» (\(p.tabs) pestañas)")      // (nunca el texto)
        return p
    }

    /// «Pegar» en la revisión: ¿sigue yendo a las mismas pestañas? Si no (MultiExec), `p` lleva el número nuevo y se
    /// vuelve a preguntar.
    public func accepts(_ p: inout PendingPaste, in s: any ConnectionHost) -> Bool {
        guard p.moves(to: reach(s)) else { return true }
        DebugLog.log("pegar", "revisión: ahora va a \(p.tabs) pestañas; se vuelve a preguntar")
        return false
    }

    /// Pegado seguro: línea a línea en la pestaña elegida o, con `toAll`, en las de MultiExec. `only`: sólo en esa.
    public func paste(_ text: String, allowDangerous: Bool, toAll: Bool, only: (any ConnectionHost)? = nil) async {
        guard let window else { return }
        let paster = SafePaster(allowDangerous: allowDangerous)
        if toAll, only == nil {
            let sw = sharedGate.begin()
            defer { sharedGate.end(sw) }
            let ids = Set(multiExec.terminals.filter(multiExec.accepts).compactMap { ($0 as? any ConnectionHost)?.id })
            guard let ticket = reservations.reserve(ids) else { window.status = Self.reservedText; return }
            defer { reservations.release(ticket) }
            let reports = await multiExec.paste(text, paster: paster, abort: sw)
            let failed = reports.contains { $0.outcome != .completed }
            window.status = (failed ? "✗ " : "") + L("Pegado en \(reports.count): ") + reports.map(\.summary).joined(separator: " · ")
        } else if let s = only ?? window.activeTab {
            guard s.route.acceptsMultiExec, takesOrders(s) else { window.status = L("✗ El pegado seguro requiere una pestaña SSH/Telnet autenticada"); return }
            guard let ticket = reservations.reserve([s.id]) else { window.status = Self.reservedText; return }
            let sw = s.gate.begin()
            defer { s.gate.end(sw); reservations.release(ticket) }
            window.status = await paster.paste(text, into: s, abort: sw).summary
        }
    }

    // MARK: - listas de equipos

    public func run(_ list: JumpList) async {
        guard let window else { return }
        let sw = sharedGate.begin()
        defer { sharedGate.end(sw) }
        var byDevice: [Endpoint: any ConnectionHost] = [:]
        defer { byDevice.values.forEach { onTheWay.remove($0.id) } }
        let runner = JumpBatchRunner(list: list, settings: listPace, store: window.store, policy: window.policy,
                                     ledger: window.ledger, abort: sw) { [weak self, weak window] d in
            guard let window, var r = try? window.sessions.route(to: window.sessions.profile(named: list.jump) ?? SessionProfile(name: list.jump))
            else { return nil }
            r.title = d.host
            byDevice[d] = window.openTab(r)
            if let id = byDevice[d]?.id { self?.onTheWay.insert(id) }
            return byDevice[d]
        }
        runner.onChange = { [weak self] d, st in
            // ya en el salto: la del equipo la escribe la lista (un solo intento, nunca dos)
            if st == .connecting { byDevice[d]?.passwords.mode = .off }
            if st == .connected {                                             // (ya dentro: lo siguiente es tuyo)
                self?.restorePasswordMode(byDevice[d])
                if let id = byDevice[d]?.id { self?.onTheWay.remove(id) }
            }
            self?.window?.status = "\(list.name) · \(d.host): \(st.texto)"
        }
        await runner.run()
        // (sólo las que se quedaron en el salto sin probar contraseña; nunca una denegada)
        for _ in 0..<runner.settings.maxRetries where !sw.isTripped { await runner.retryFailed() }
        byDevice.values.forEach { restorePasswordMode($0) }                  // (la lista ha terminado)
        let ok = runner.status.values.filter { $0 == .connected }.count
        window.status = L("\(list.name): \(ok)/\(list.devices.count) dentro")
        // juntas en una vista; las que se han quedado en el salto, fuera de MultiExec (nada se ejecuta en el salto)
        let opened = list.devices.compactMap { byDevice[$0] }
        guard opened.count > 1 else { return }
        window.showTogether(opened, stuck: list.devices.filter { runner.status[$0] != .connected }.compactMap { byDevice[$0] })
    }

    /// Una pestaña de una lista vuelve al modo de Ajustes → Contraseñas (la lista lo apaga mientras escribe ella la del
    /// equipo). Sin el contexto que armó el ssh de la lista: lo que haya en pantalla no se escribe solo después.
    private func restorePasswordMode(_ s: (any ConnectionHost)?) {
        guard let s, let window, s.route.usesPasswords, s.passwords.mode != window.devicePasswordMode else { return }
        s.cancelPasswordContext()
        s.passwords.mode = window.devicePasswordMode
    }

    // MARK: - macros

    /// Grabar en la pestaña elegida (o parar y abrir el editor con lo grabado).
    public func toggleRecording() {
        if recording != nil { stopRecording(); return }
        guard let window, let s = window.activeTab, !s.exited, s.showsTerminal else {
            window?.status = L("✗ Para grabar una macro, abre antes una pestaña de terminal")
            return
        }
        let r = MacroRecorder()
        r.awaitingAuth = multiExec.awaitingAuth
        recorder = r
        recording = s.id
        DebugLog.log("macros", "grabando en «\(s.title)»")
        window.status = L("● Grabando una macro en «\(s.title)»: escribe las órdenes (las contraseñas no se graban)")
        window.focus(s)
    }

    public func stopRecording() {
        guard let r = recorder, let window else { return }
        recorder = nil
        recording = nil
        DebugLog.log("macros", "grabación parada: \(r.lines.count) líneas, \(r.skipped) sin grabar")
        guard !r.lines.isEmpty else {
            window.status = L("Grabación parada: no hay órdenes que guardar")
            return
        }
        macroDraft = window.macros.recordedMacro(r.lines)
        window.status = L("■ Grabadas \(r.lines.count) órdenes") + (r.skipped > 0 ? L(" · \(r.skipped) sin grabar (secretos)") : "")
        window.showMacroDraft()
    }

    /// Reproduce una macro en la pestaña elegida o en las de MultiExec que aceptan lo repartido. Sólo desde un clic.
    public func run(_ m: Macro, toAll: Bool) async {
        guard let window else { return }
        if let p = m.problem { window.status = L("✗ Macro «\(m.name)»: \(p)"); return }
        guard !macroRunning else { window.status = L("⏳ Ya hay una macro en marcha (■ para pararla)"); return }
        let targets = targets(toAll: toAll)
        guard !targets.isEmpty else { window.status = L("✗ No hay ninguna pestaña donde reproducir «\(m.name)»"); return }
        if targets.contains(where: { $0.id == recording }) {
            window.status = L("✗ Para la grabación antes de reproducir una macro en esa pestaña")
            return
        }
        let names = targets.map(\.title).joined(separator: ", ")
        if m.confirm, !(await window.confirm(L("¿Reproducir «\(m.name)»?"), L("\(m.lines.count) órdenes en \(names)"),
                                             ok: L("Reproducir"), dangerous: false)) { return }
        let dangerous = m.dangerousLines
        if !dangerous.isEmpty, !(await window.confirm(L("«\(m.name)» lleva órdenes peligrosas"), Self.warning(dangerous, in: names),
                                                      ok: L("Reproducir igualmente"), dangerous: true)) {
            window.status = L("⎋ «\(m.name)» no se ha reproducido")
            return
        }
        // (tras el aviso pueden haberse cerrado o haber empezado a autenticarse: se vuelve a mirar)
        let live = targets.filter { window.isOpen($0) && !$0.exited && (toAll ? multiExec.accepts($0) : takesOrders($0)) }
        guard !live.isEmpty else { return }
        guard let ticket = reservations.reserve(Set(live.map(\.id))) else { window.status = Self.reservedText; return }
        let player = MacroPlayer(allowDangerous: !dangerous.isEmpty)
        macroRunning = true
        DebugLog.log("macros", "«\(m.name)» en \(live.map(\.title))")
        window.status = L("▶ «\(m.name)»") + (live.count > 1 ? " ×\(live.count)" : "") + L(" · Esc para cortar")
        defer { macroRunning = false; reservations.release(ticket) }
        if toAll {
            let sw = sharedGate.begin()
            defer { sharedGate.end(sw) }
            let tasks = live.map { s in Task { @MainActor in await player.run(m, on: s, abort: sw) } }
            var reports: [MacroReport] = []
            for t in tasks { reports.append(await t.value) }
            let failed = reports.contains { $0.outcome != .completed }
            window.status = (failed ? "✗ " : "") + L("«\(m.name)» en \(reports.count): ") + reports.map(\.summary).joined(separator: " · ")
        } else if let s = live.first {
            let sw = s.gate.begin()
            defer { s.gate.end(sw) }
            window.status = "\(await player.run(m, on: s, abort: sw).summary) · «\(m.name)»"
        }
    }

    // MARK: - botones (como la barra de NetDeck)

    /// Clic en un botón (o su tecla): en la pestaña elegida, o en todas las de MultiExec. `values`: sus huecos, ya
    /// rellenos. `only`: sólo en esa pestaña, que está sola en su ventana.
    public func run(_ b: CommandButton, values: [String: String]? = nil, only: (any ConnectionHost)? = nil) {
        guard let window else { return }
        if values == nil, !b.holes.isEmpty, b.mode == .run || b.mode == .type { return window.fill(b, only: only) }
        let cmd = values.map(b.filled) ?? b.command
        let targets = targets(toAll: window.multiExecOn, only: only)
        if b.mode != .session, targets.contains(where: { reservations.contains($0.id) }) { window.status = Self.reservedText; return }
        DebugLog.log("botones", "«\(b.name)» (\(b.mode.rawValue)) en \(targets.map(\.title))")
        // (nunca una orden en una petición de contraseña: iría como contraseña; se dice por qué en vez de «▶»)
        if targets.isEmpty, b.mode == .type || b.mode == .run { window.status = whyNot(b, only: only); return }
        let active = only ?? window.activeTab
        switch b.mode {
        case .session: window.connect(to: cmd); return window.focus(nil)
        case .type: targets.forEach { $0.send(cmd) }
        case .run: guard send(cmd, of: b, to: targets, only: only) else { return }
        case .pass:
            guard let active else { return }
            // (lo que no es una del Llavero no se enseña ni se registra: puede ser la contraseña escrita a la vista)
            guard window.mayHaveCredential(cmd) else { return missingCredential(b) }
            typePassword(.named(cmd), in: active)
        case .clave:
            guard let active else { return }
            typeLiteral(cmd, of: b, in: active)
        case .login:
            guard let active, login(cmd, of: b, in: active) else { return }
        }
        window.status = "▶ \(b.name)" + (targets.count > 1 ? " ×\(targets.count)" : "")
        window.focus(only)
    }

    private func whyNot(_ b: CommandButton, only: (any ConnectionHost)?) -> String {
        guard let window, let s = only ?? (window.multiExecOn ? nil : window.activeTab) else {
            return L("✗ Botón «\(b.name)»: ninguna pestaña puede recibirlo ahora")
        }
        if SecretPrompt.asks(s.cursorLine) {
            return L("✗ Botón «\(b.name)»: «\(s.title)» pide una contraseña; no escribo órdenes ahí (usa un botón de contraseña)")
        }
        if s.route.usesPasswords, !s.loggedIn, !s.exited { return L("✗ Botón «\(b.name)»: «\(s.title)» aún no ha entrado en el equipo") }
        return L("✗ Botón «\(b.name)»: ninguna pestaña puede recibirlo ahora")
    }

    /// Las órdenes de un botón; false si antes hay que confirmarlas.
    private func send(_ cmd: String, of b: CommandButton, to targets: [any ConnectionHost], only: (any ConnectionHost)?) -> Bool {
        let lines = CommandButton.lines(cmd)
        let dangerous = lines.filter(PasteRules.dangerous.matches)
        guard dangerous.isEmpty else {
            // (cada pulsación pregunta; también en las pestañas locales, donde los botones funcionan a propósito)
            Task { [weak window] in
                guard let window else { return }
                let names = targets.map(\.title).joined(separator: ", ")
                let ok = await window.confirm(L("«\(b.name)» lleva órdenes peligrosas"), Self.warning(dangerous, in: names),
                                              ok: L("Enviar igualmente"), dangerous: true)
                defer { window.focus(only) }
                guard ok else { window.status = L("⎋ Botón «\(b.name)»: no se ha enviado"); return }
                // (tras el aviso pueden haberse cerrado o haber empezado a autenticarse: se vuelve a mirar)
                let live = self.targets(toAll: window.multiExecOn, only: only)
                guard !live.isEmpty, !live.contains(where: { reservations.contains($0.id) }) else {
                    window.status = L("✗ Botón «\(b.name)»: ninguna pestaña puede recibirlo ahora")
                    return
                }
                write(lines, in: live, only: only)
                window.status = "▶ \(b.name)" + (live.count > 1 ? " ×\(live.count)" : "")
            }
            return false
        }
        write(lines, in: targets, only: only)
        return true
    }

    /// Una sola orden, tal cual; varias, con el pegado seguro (ya confirmadas).
    private func write(_ lines: [String], in targets: [any ConnectionHost], only: (any ConnectionHost)?) {
        if lines.count == 1 {
            targets.forEach { $0.sendLine(lines[0]) }
        } else {
            let all = window?.multiExecOn == true
            Task { await paste(lines.joined(separator: "\n"), allowDangerous: true, toAll: all, only: only) }
        }
    }

    /// La contraseña escrita en el propio botón.
    private func typeLiteral(_ password: String, of b: CommandButton, in s: any ConnectionHost) {
        Task { [weak window] in
            let result = await s.passwords.typeLiteral(password, button: b.name, into: s)
            if result == .typed { window?.setNotice(nil, in: s) }
            if result == .missing {
                window?.status = L("🔑 Botón «\(b.name)»: no tiene contraseña; escríbela en Ajustes → Botones")
            } else if let text = result.manualStatus(.named(b.name), in: s.title) { window?.status = text }
        }
    }

    /// Usuario y contraseña de un botón; false si no se hace (ya está dicho por qué).
    private func login(_ cmd: String, of b: CommandButton, in s: any ConnectionHost) -> Bool {
        guard let window else { return false }
        guard let parts = CommandButton.loginParts(cmd), !parts.user.isEmpty, !parts.credential.isEmpty else {
            window.status = L("✗ Botón «\(b.name)»: el login es «usuario / nombre-de-la-contraseña»")
            return false
        }
        guard window.mayHaveCredential(parts.credential) else { missingCredential(b); return false }
        // (ya piden la contraseña: sólo si es de su usuario, y con bloqueos y seguimiento como la del menú 🔑)
        if PasswordPrompt.acceptsManual(s.cursorLine) {
            if let other = PasswordPrompt.otherUser(than: parts.user, cursorLine: s.cursorLine, above: s.linesAbove(3)) {
                window.status = L("✗ Botón «\(b.name)»: piden la contraseña de «\(other)», no la de «\(parts.user)»")
            } else {
                typePassword(.named(parts.credential), in: s)
            }
            return false
        }
        // (dos pulsaciones seguidas: la segunda no lanza otra secuencia en la misma pestaña)
        guard loginsRunning.insert(s.id).inserted else { window.status = Self.reservedText; return false }
        Task { [weak window] in
            let sw = s.gate.begin()
            defer { s.gate.end(sw); loginsRunning.remove(s.id) }
            s.cancelPasswordContext()
            s.passwords.commandUser = parts.user
            s.passwords.commandJumpUsers = []
            guard let store = window?.store else { return }
            let r = await InputScript.login(user: parts.user, credential: .named(parts.credential)).run(on: s, store: store, abort: sw)
            window?.status = L("🔑 Login «\(b.name)»: \(r.loginText)")
        }
        return true
    }

    private func missingCredential(_ b: CommandButton) {
        window?.status = L("🔑 Botón «\(b.name)»: su contraseña no está en el Llavero; edítalo en Ajustes → Botones")
    }

    // MARK: - a quién

    /// A quién va una macro o un botón: la pestaña elegida o, con MultiExec, las que aceptan lo repartido (no las que se
    /// están autenticando: lo escrito iría como contraseña).
    private func targets(toAll: Bool, only: (any ConnectionHost)? = nil) -> [any ConnectionHost] {
        guard let window else { return [] }
        if toAll, only == nil { return window.multiExecTabs.filter { multiExec.accepts($0) } }
        return [only ?? window.activeTab].compactMap { $0 }.filter(takesOrders)
    }

    /// Se le pueden escribir órdenes: ha entrado, enseña su terminal y no pide un secreto.
    private func takesOrders(_ s: any ConnectionHost) -> Bool {
        !s.exited && (!s.route.usesPasswords || s.loggedIn) && !SecretPrompt.asks(s.cursorLine) && s.showsTerminal
    }

    /// Las órdenes peligrosas de una macro o un botón (sin sus secretos) y dónde irían.
    private static func warning(_ lines: [String], in names: String) -> String {
        lines.prefix(5).map { SecretMask.masked(PasteRules.visible($0)) }.joined(separator: "\n") + L("\n\nEn: \(names)")
    }
}

extension PasteReport {
    /// Cómo ha ido, para la barra de estado.
    public var summary: String {
        switch outcome {
        case .completed: L("✓ \(sent)/\(total) líneas")
        case .aborted: L("⎋ parado en \(sent)/\(total)")
        case .deviceError(let l, let out): L("✗ error en la línea \(l): \(out)")
        case .pager(let l): L("✗ paginador en la línea \(l) (falta «terminal length 0»)")
        case .timeout(let l): L("✗ sin prompt tras la línea \(l)")
        case .dangerousNotConfirmed(let l, let c): L("✗ línea \(l) peligrosa sin confirmar: \(SecretMask.masked(PasteRules.visible(c)))")
        case .passwordPrompt(0): L("🔑 piden contraseña: no pego nada ahí")
        case .passwordPrompt(let l): L("🔑 piden contraseña tras la línea \(l): paro (la siguiente iría como contraseña)")
        }
    }
}

extension MacroReport {
    /// Cómo ha ido, para la barra de estado.
    public var summary: String {
        switch outcome {
        case .completed: L("✓ \(sent)/\(total) órdenes")
        case .aborted: L("⎋ parada en \(sent)/\(total)")
        case .deviceError(let n, let out): L("✗ error en el paso \(n): \(out)")
        case .pager(let n): L("✗ paginador en el paso \(n) (falta «terminal length 0»)")
        case .timeout(let n): L("✗ sin respuesta a tiempo en el paso \(n)")
        case .dangerousNotConfirmed(let n, let c): L("✗ paso \(n) peligroso sin confirmar: \(SecretMask.masked(PasteRules.visible(c)))")
        case .secretPrompt(let n): L("🔑 piden contraseña en el paso \(n): paro (no escribo nada ahí)")
        case .invalid(let p): L("✗ macro no válida: \(p)")
        }
    }
}
