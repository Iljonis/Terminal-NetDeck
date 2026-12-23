import Foundation
import Observation

/// Lo que se edita en Ajustes → Botones, igual en las dos apps: la copia sin guardar de botones.txt, el botón elegido y lo
/// que se puede hacer con ellos. Cada app pinta la lista y el formulario, y dice en `Host` dónde se guardan.
@MainActor @Observable
public final class ButtonDraft {
    @MainActor
    public struct Host {
        /// Los de la barra, leídos ahora.
        var load: () -> ButtonFile
        /// Los guarda; el motivo, si no se ha podido.
        var store: (ButtonFile) -> String?
        /// false: aún no hay archivo y lo que se ve son los de ejemplo.
        var exists: () -> Bool
        /// La categoría que enseña la barra, y cómo cambiarla (al renombrarla aquí).
        var group: () -> String
        var setGroup: (String) -> Void
        var ask: EditorAsk

        public init(load: @escaping () -> ButtonFile, store: @escaping (ButtonFile) -> String?, exists: @escaping () -> Bool,
                    group: @escaping () -> String, setGroup: @escaping (String) -> Void, ask: EditorAsk) {
            (self.load, self.store, self.exists) = (load, store, exists)
            (self.group, self.setGroup, self.ask) = (group, setGroup, ask)
        }
    }

    public var file = ButtonFile()
    public private(set) var saved = ButtonFile()
    public var selected: CommandButton.ID?
    public var message = ""
    @ObservationIgnored private let once = OneAtATime()
    /// Aún no hay botones.txt: los de ejemplo lo crean al guardarlos.
    @ObservationIgnored private var fileMissing = false

    public init() {}

    public var index: Int? { file.buttons.firstIndex { $0.id == selected } }
    public var button: CommandButton? { index.map { file.buttons[$0] } }
    public var dirty: Bool { file.render() != saved.render() }

    /// `choosing`: el botón de la barra desde el que se ha abierto (al leer el archivo, sus ids son otros).
    public func load(_ host: Host, choosing: CommandButton? = nil) {
        file = host.load()
        saved = file
        if let choosing { selected = (file.buttons.first { $0.id == choosing.id } ?? file.buttons.first { $0 == choosing })?.id }
        chooseSome()
        fileMissing = !host.exists()
        noteSamples()
    }

    /// `false`: no se ha podido (el motivo, en el mensaje).
    @discardableResult
    public func save(_ host: Host) -> Bool {
        if let why = problem ?? host.store(file) {
            message = "✗ \(why)"
            return false
        }
        saved = file
        fileMissing = false
        message = L("✓ Guardados")
        return true
    }

    /// Antes de cerrar los Ajustes o de salir de su sección.
    public func leave(_ host: Host) async -> Bool {
        guard dirty else { return true }
        return await host.ask.leave(L("Los botones tienen cambios sin guardar")) { save(host) }
    }

    /// Con cambios se pregunta antes: leer el archivo los quita.
    public func reload(_ host: Host) {
        once { [self] in if await leave(host) { load(host) } }
    }

    /// Lo que rompería botones.txt: el nombre y la categoría van entre « :: ».
    private var problem: String? {
        file.buttons.first { $0.name.trimmed.isEmpty || " \($0.name) ".contains(" :: ") || !ButtonFile.validGroup($0.group) }
            .map { L("«\($0.name)»: el nombre y la categoría no pueden estar vacíos ni llevar «::»") }
    }

    private func chooseSome() {
        if button == nil { selected = file.buttons.first?.id }
    }

    // MARK: botones

    /// Cambia un botón por su id: mientras se elegía un color o se guardaba su contraseña, el elegido pudo ser otro.
    public func edit(_ id: CommandButton.ID, _ change: (inout CommandButton) -> Void) {
        guard let i = file.buttons.firstIndex(where: { $0.id == id }) else { return }
        change(&file.buttons[i])
    }

    /// Su contraseña se acaba de guardar en el Llavero: el botón se queda con su nombre. `result`: lo que ha dicho el Llavero.
    public func use(_ ref: CredentialRef, in id: CommandButton.ID, _ result: String) {
        edit(id) {
            if $0.mode == .clave { $0.mode = .pass }
            $0.credential = ref.account
        }
        message = result + " · " + L("pulsa «Guardar» para quitarla de botones.txt (sus copias .anterior y .original la conservan)")
    }

    /// El aviso de su tecla rápida, si también la tiene otro.
    public var hotkeyNote: String? {
        guard let k = button?.hotkey, file.buttons.filter({ $0.hotkey == k }).count > 1 else { return nil }
        return L("La tecla \(k) la usa otro botón")
    }

    /// Uno nuevo, el último de su categoría: la que se diga, la del elegido o la que enseña la barra.
    public func add(in group: String? = nil, _ host: Host) {
        let g = group ?? button?.group ?? host.group()
        let b = CommandButton(group: g.isEmpty ? "General" : g, mode: .run, name: L("Nuevo"), command: "")
        file.buttons.insert(b, at: (file.buttons.lastIndex { $0.group == b.group }).map { $0 + 1 } ?? file.buttons.count)
        selected = b.id
    }

    public func duplicate(_ id: CommandButton.ID? = nil) {
        guard let id = id ?? selected else { return }
        selected = file.duplicateButton(id, suffix: L(" (copia)")) ?? selected
    }

    public func remove(_ id: CommandButton.ID? = nil) {
        guard let i = file.buttons.firstIndex(where: { $0.id == id ?? selected }) else { return }
        file.buttons.remove(at: i)
        selected = file.buttons.indices.contains(i) ? file.buttons[i].id : file.buttons.last?.id
    }

    /// Un puesto arriba o abajo dentro de su categoría.
    public func move(_ step: Int) {
        if let selected { file.moveButton(selected, by: step) }
    }

    public func removeRepeats() {
        let n = file.removeIdenticalRepeats()
        chooseSome()
        message = L("\(n) quitados · pulsa «Guardar»")
    }

    /// Instalación nueva: la barra empieza vacía; éstos no se guardan hasta pulsar «Guardar».
    public func useSamples() {
        file = ButtonFile.samples
        chooseSome()
        noteSamples()
    }

    /// Sólo con botones a la vista: con la lista vacía no hay ejemplos que guardar.
    private func noteSamples() {
        message = fileMissing && !file.buttons.isEmpty ? L("Botones de ejemplo: «Guardar» para crear el archivo") : ""
    }

    // MARK: categorías (el orden, el del archivo)

    /// `moving`: el botón que se pasa a ella (desde «Mover a la categoría»); si no, empieza con uno nuevo.
    public func addGroup(moving id: CommandButton.ID? = nil, _ host: Host) {
        once { [self] in
            guard let name = await host.ask.name(L("Nombre de la categoría nueva")) else { return }
            if let id {
                if !ButtonFile.validGroup(name) { message = Self.badGroup } else { file.moveButton(id, toGroup: name) }
            } else if file.groups.contains(name) {
                message = L("Ya hay una categoría «\(name)»")
            } else if let new = file.addGroup(name, buttonName: L("Nuevo")) {
                selected = new
            } else {
                message = Self.badGroup
            }
        }
    }

    public func renameGroup(_ g: String, _ host: Host) {
        once { [self] in
            guard let name = await host.ask.name(L("Renombrar la categoría «\(g)»"), value: g), name != g else { return }
            guard ButtonFile.validGroup(name) else { message = Self.badGroup; return }
            if file.groups.contains(name) {
                guard await host.ask.confirm(L("Ya hay una categoría «\(name)»: ¿juntarlas?"), Self.untilSaved, ok: L("Juntar")) else { return }
            }
            file.renameGroup(g, to: name)
            if host.group() == g { host.setGroup(name) }
        }
    }

    /// Con sus botones o pasándolos a otra.
    public func removeGroup(_ g: String, movingTo other: String? = nil, _ host: Host) {
        if let other { file.removeGroup(g, movingTo: other); return }
        once { [self] in
            let n = file.buttons.filter { $0.group == g }.count
            guard await host.ask.confirm(L("¿Borrar la categoría «\(g)» y sus \(n) botones?"), Self.untilSaved, ok: L("Borrar")) else { return }
            file.removeGroup(g)
            chooseSome()
        }
    }

    private static var badGroup: String { L("Nombre no válido (sin «::» ni «#» delante)") }
    private static var untilSaved: String { L("No se guarda hasta que pulses «Guardar» (queda copia en botones.txt.anterior).") }

    // MARK: importar y exportar

    /// Un botones.txt de otro: se añaden a los tuyos (sin repetir) o los sustituyen. Queda en el editor hasta «Guardar».
    public func importFile(_ url: URL, _ host: Host) {
        let name = url.lastPathComponent
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= 1_000_000 else { message = L("✗ \(name) es demasiado grande para ser un botones.txt"); return }
        let other: ButtonFile
        do { other = try ButtonFile(contentsOf: url) } catch {
            ErrorLog.error("botones", "importar \(name): \(error.localizedDescription)")
            message = L("✗ No se ha podido leer \(name) (¿es un texto UTF-8?)")
            return
        }
        guard !other.buttons.isEmpty else {
            message = L("✗ \(name) no tiene botones (formato «Grupo :: modo :: Nombre :: comando»)")
            return
        }
        let skipped = other.problems.isEmpty ? "" : L(" · \(String(other.problems.count)) líneas mal escritas se han saltado")
        once { [self] in
            var replace = file.buttons.isEmpty
            if !replace {
                let answer = await host.ask(L("Importar \(String(other.buttons.count)) botones de \(name)"),
                                            L("«Añadir» los junta con los tuyos (los repetidos no se duplican); «Sustituir» deja sólo los importados."),
                                            buttons: [L("Añadir"), L("Sustituir"), L("Cancelar")], destructive: 1)
                guard answer == 0 || answer == 1 else { return }
                replace = answer == 1
            }
            if replace {
                file.buttons = other.buttons
                message = L("✓ \(String(other.buttons.count)) botones importados: «Guardar» para quedártelos") + skipped
            } else {
                let r = file.merge(other)
                message = L("✓ \(String(r.added)) añadidos, \(String(r.repeated)) ya los tenías: «Guardar» para quedártelos") + skipped
            }
            selected = file.buttons.first?.id
            DebugLog.log("botones", "importados de \(name) (\(replace ? "sustituir" : "añadir"))")
        }
    }

    /// Lo que hay en el editor a un .txt con el mismo formato (para pasárselo a otro), sin las contraseñas.
    public func exportFile(to url: URL) {
        do {
            try file.withoutSecrets.save(to: url)       // (SafeFile: copia .anterior si ya había uno y sólo para ti)
            message = L("✓ \(String(file.buttons.count)) botones exportados a \(url.lastPathComponent)")
        } catch {
            ErrorLog.error("botones", "exportar \(url.lastPathComponent): \(error.localizedDescription)")
            message = "✗ \(error.localizedDescription)"
        }
    }
}

// MARK: - el formulario de un botón

extension CommandButton {
    /// (las dos de contraseña son un solo modo: el origen se elige aparte)
    public static var modeOptions: FormOptions<Mode> { Mode.allCases.filter { $0 != .clave }.map { ($0, $0.title) } }
    public static var originOptions: FormOptions<Mode> { [(.pass, L("Del Llavero")), (.clave, L("Escrita en el botón"))] }

    public var formMode: Mode {
        get { mode == .clave ? .pass : mode }
        set {
            guard newValue != formMode else { return }
            if mode == .clave { command = "" }          // (lo escrito en el botón no pasa a la vista)
            mode = newValue
        }
    }

    /// De dónde sale la contraseña: al cambiarlo, lo que hubiera se quita.
    public var origin: Mode {
        get { mode }
        set {
            guard newValue != mode else { return }
            (command, mode) = ("", newValue)
        }
    }

    /// La contraseña escrita en el botón, en una línea: un salto pegado rompería botones.txt («\r\n» es un solo carácter,
    /// de ahí `isNewline`).
    public var written: String {
        get { command }
        set { command = newValue.filter { !$0.isNewline } }
    }

    /// Lo que pone un campo de una sola línea: el nombre del botón.
    public var typedName: String {
        get { name }
        set { name = newValue.filter { !$0.isNewline } }
    }

    public var loginUser: String {
        get { Self.loginParts(command)?.user ?? command.trimmed }
        set { command = "\(newValue.trimmed) / \(loginCredential)" }
    }

    public var loginCredential: String {
        get { Self.loginParts(command)?.credential ?? "" }
        set { command = "\(loginUser) / \(newValue)" }
    }

    /// La contraseña con nombre que usa: la de «pass» o la de «login».
    public var credential: String {
        get { mode == .login ? loginCredential : command }
        set { if mode == .login { loginCredential = newValue } else { command = newValue } }
    }

    /// Lo que no es una de ellas no se enseña: puede ser la contraseña. `known`: puede serlo (la lista no se ha leído aún).
    public func credentialOptions(_ names: [String], known: Bool) -> FormOptions<String> {
        [("", L("(elige una)"))] + names.map { ($0, $0) }
            + (credential.isEmpty || names.contains(credential) ? []
                : [(credential, known ? "••••" : L("•••• (no está en el Llavero)"))])
    }

    public func sessionOptions(_ profiles: [SessionProfile]) -> FormOptions<String> {
        [("", L("(elige una)"))] + profiles.map { ($0.name, $0.displayName) }
            + (command.isEmpty || profiles.contains { $0.name == command } ? [] : [(command, L("\(command) (no está en tus sesiones)"))])
    }

    /// Una tecla escrita a mano en botones.txt que no esté entre las que se ofrecen no se pierde.
    public var hotkeyOptions: FormOptions<String> {
        let keys = (1...12).flatMap { n in ["", "S-", "M-", "C-"].map { "\($0)F\(n)" } }
        return [("", L("(ninguna)"))] + (keys + (hotkey.map { keys.contains($0) ? [] : [$0] } ?? [])).map { ($0, Self.keyName($0)) }
    }

    public var hotkeyText: String {
        get { hotkey ?? "" }
        set { hotkey = newValue.isEmpty ? nil : newValue }
    }

    /// «S-F5» como se dice en cada sistema: «⇧F5» en el Mac, «Mayús+F5» en Windows.
    public static func keyName(_ k: String) -> String {
        #if os(Windows)
        k.replacingOccurrences(of: "C-", with: L("Ctrl+")).replacingOccurrences(of: "M-", with: L("Alt+"))
            .replacingOccurrences(of: "S-", with: L("Mayús+"))
        #else
        k.replacingOccurrences(of: "S-", with: "⇧").replacingOccurrences(of: "M-", with: "⌥").replacingOccurrences(of: "C-", with: "⌃")
        #endif
    }

    public func colorNote(in t: Theme) -> String {
        let name = tint(in: t).nombre
        return color == nil ? L("\(name) (el del modo)") : name
    }

    public var prompt: String {
        switch mode {
        case .run: L("Orden (varias con « ;; »)")
        case .type: L("Texto a escribir")
        case .pass, .clave: L("Contraseña")
        case .login: L("Usuario")
        case .session: L("Sesión")
        }
    }

    public var help: String {
        switch mode {
        case .run: L("Escribe la orden y pulsa Intro. Varias: una a una esperando al equipo (se para si da error). Huecos: {{interfaz}}, {{vlan=100}}.")
        case .type: L("Sólo la escribe, para que la completes tú. También admite huecos {{…}}.")
        case .pass: L("Escribe esa contraseña del Llavero + Intro, sólo si la línea pide «Password:» (si no, no hace nada).")
        case .clave: L("Escribe la contraseña de este botón + Intro, sólo si la línea pide «Password:» (si no, no hace nada).")
        case .login: L("Escribe el usuario cuando pidan «Username:/login:» y luego su contraseña cuando la pidan.")
        case .session: L("Abre una pestaña con esa sesión.")
        }
    }
}
