import Foundation
import NetDeckCore
import WinUI

/// Túneles SSH como la hoja `TunnelSheet` del Mac: la lista con su estado a la izquierda (+, Duplicar, Borrar…) y el
/// elegido a la derecha; abajo, «Cerrar», «Guardar» e «Iniciar»/«Parar». Los datos son los de `TunnelLibrary`
/// (tuneles.json); en la demo, sólo en memoria. Lo que no es pintar está en `TunnelEditing` (núcleo). Arrancar y parar
/// los ssh lo hace la ventana con `TunnelManager`: el panel avisa por `onStart` y `onStop`. // no verificado en Windows
final class PanelTuneles {
    let view = ScrollViewer()
    var library = TunnelLibrary()
    /// false en la demo: no se lee ni se escribe tuneles.json.
    var persist = true
    var sessionNames: () -> [String] = { [] }
    var stateOf: (Tunnel.ID) -> TunnelState = { _ in .stopped }
    var onStart: ((Tunnel) -> Void)?
    var onStop: ((Tunnel.ID) -> Void)?
    var onForget: ((Tunnel.ID) -> Void)?
    var onClose: (() -> Void)?

    private var draft = Tunnel(name: "tunel")
    /// Lo guardado del elegido (nil: nuevo, sin guardar).
    private var baseline: Tunnel?
    private var bySession = true
    /// El usuario lo ha cambiado (o viene de duplicar): se pregunta antes de dejarlo y se conserva al volver a abrir.
    private var touched = false
    private var loaded = false
    private var loadError: String?
    private var message = ""

    // (los contenedores se hacen de nuevo en cada `build`, con el tema de entonces)
    private var header = StackPanel()
    private var list = StackPanel()
    private var editor = StackPanel()
    private var question = StackPanel()
    private var notes = StackPanel()
    private var statusText = TextBlock()
    private var saveButton = Button()
    private var runButton = Button()
    private var deleteButton = Button()
    /// Cómo repintar el estado de cada fila de la lista sin rehacerla.
    private var rowPainters: [() -> Void] = []

    private var dirty: Bool { baseline != draft }

    init() {
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
    }

    // MARK: - lo que llama la ventana

    /// Al abrir el panel: lee tuneles.json (una vez) y se pinta con el tema de ahora.
    func show() {
        if persist, !loaded {
            let result = TunnelLibrary.load()
            library = result.library
            loadError = result.error
            if let error = result.error {
                message = "\u{2717} " + error
            } else if !result.warnings.isEmpty {
                message = "\u{2717} " + L("\(result.warnings.count) ignorados: ")
                    + result.warnings.prefix(2).joined(separator: " · ")
            }
            loaded = true
        }
        if !touched { pick(library.tunnel(draft.id)?.id ?? library.tunnels.first?.id) }
        build()
    }

    /// Cambios de estado de los túneles: sin rehacer el formulario (no se pierde lo que se está escribiendo) ni la lista
    /// (el botón que se está pulsando sería otro al soltar, y el clic se perdería).
    func stateChanged() {
        for paint in rowPainters { paint() }
        drawNotes()
        drawButtons()
    }

    func setStatus(_ text: String) {
        message = text
        drawStatus()
    }

    private func refresh() {
        drawList()
        drawNotes()
        drawButtons()
    }

    // MARK: - armazón

    private func build() {
        let e = EstiloMac.actual
        let root = StackPanel()
        root.spacing = 8
        root.margin = Thickness(left: 4, top: 0, right: 4, bottom: 4)

        let columns = Grid()
        columns.columnSpacing = 10
        for (width, unit) in [(250.0, GridUnitType.pixel), (1, .star)] {
            let c = ColumnDefinition()
            c.width = GridLength(value: width, gridUnitType: unit)
            columns.columnDefinitions.append(c)
        }
        columns.minHeight = 420

        header = StackPanel()
        list = StackPanel()
        editor = StackPanel()
        question = StackPanel()
        let left = StackPanel()
        left.spacing = 6
        header.orientation = .horizontal
        header.spacing = 8
        header.margin = Thickness(left: 12, top: 12, right: 12, bottom: 4)
        list.spacing = 1
        list.margin = Thickness(left: 8, top: 0, right: 8, bottom: 0)
        deleteButton = e.botonIcono(Glifo.papelera, ayuda: L("Borrar…"), id: "Tuneles_Borrar") { [weak self] in
            self?.askRemove()
        }
        let tools = e.enLinea([
            e.botonIcono(Glifo.mas, ayuda: L("Nuevo"), id: "Tuneles_Nuevo") { [weak self] in
                self?.leave { [weak self] in self?.pick(nil); self?.build() }
            },
            e.botonIcono(Glifo.duplicar, ayuda: L("Duplicar"), id: "Tuneles_Duplicar") { [weak self] in
                self?.duplicate()
            },
            deleteButton,
        ], separacion: 6)
        tools.margin = Thickness(left: 8, top: 6, right: 8, bottom: 8)
        for part in [header as FrameworkElement, list, tools] { left.children.append(part) }
        let side = Border()
        side.child = left
        side.background = e.barra
        side.cornerRadius = EstiloMac.radio(8)

        editor.spacing = 10
        editor.padding = Thickness(left: 2, top: 32, right: 2, bottom: 4)   // (arriba va la ✕ de la tarjeta)
        Grid.setColumn(side, Int32(0))
        Grid.setColumn(editor, Int32(1))
        columns.children.append(side)
        columns.children.append(editor)

        question.spacing = 8
        question.visibility = .collapsed
        root.children.append(columns)
        root.children.append(question)
        root.children.append(footer(e))
        view.content = root

        buildEditor()
        refresh()
    }

    private func footer(_ e: EstiloMac) -> Grid {
        statusText = e.parrafo("", tamano: 11, apagado: true)
        statusText.verticalAlignment = .center
        AutomationProperties.setAutomationId(statusText, "Tuneles_Estado")
        let close = e.boton(L("Cerrar"), id: "Tuneles_Cerrar", glifo: Glifo.cerrar) { [weak self] in
            self?.leave { [weak self] in self?.onClose?() }
        }
        saveButton = e.boton(L("Guardar"), id: "Tuneles_Guardar", glifo: Glifo.hecho) { [weak self] in
            _ = self?.save()
        }
        runButton = Button()
        AutomationProperties.setAutomationId(runButton, "Tuneles_Iniciar")
        runButton.click.addHandler { [weak self] _, _ in self?.runOrStop() }
        let buttons = e.enLinea([close, saveButton, runButton])
        let g = Grid()
        g.columnSpacing = 8
        for unit in [GridUnitType.star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: unit)
            g.columnDefinitions.append(c)
        }
        Grid.setColumn(buttons, Int32(1))
        g.children.append(statusText)
        g.children.append(buttons)
        return g
    }

    // MARK: - lista

    private func drawList() {
        let e = EstiloMac.actual
        header.children.clear()
        header.children.append(EstiloMac.letra(L("TÚNELES"), tamano: 13, peso: 800, color: e.acento))
        header.children.append(EstiloMac.letra("\(library.tunnels.count)", tamano: 10, color: e.apagado))
        if dirty { header.children.append(EstiloMac.letra(L("● sin guardar"), tamano: 10, peso: 700, color: e.aviso)) }
        list.children.clear()
        rowPainters = []
        for tunnel in library.tunnels {
            list.children.append(row(tunnel, selected: baseline?.id == tunnel.id, unsaved: false, e))
        }
        if baseline == nil { list.children.append(row(draft, selected: true, unsaved: true, e)) }
    }

    private func color(_ state: TunnelState, _ e: EstiloMac) -> SolidColorBrush {
        switch state {
        case .stopped: e.apagado
        case .starting: e.acento                 // (el «warning» de algunos temas se confunde con el apagado)
        case .active: e.bien
        case .failed: e.mal
        }
    }

    private func row(_ tunnel: Tunnel, selected: Bool, unsaved: Bool, _ e: EstiloMac) -> Grid {
        let id = tunnel.id
        let ink = selected ? e.sobrePestana : e.texto

        let texts = StackPanel()
        texts.spacing = 1
        texts.children.append(EstiloMac.letra(tunnel.name, tamano: 12, peso: 600, color: ink))
        texts.children.append(EstiloMac.letra(unsaved ? L("(nuevo, sin guardar)") : tunnel.summary,
                                              tamano: 9.5, color: ink))
        let reason = e.parrafo("", tamano: 9.5)
        reason.foreground = e.mal
        texts.children.append(reason)
        let content = Grid()
        content.columnSpacing = 8
        for unit in [GridUnitType.auto, .star] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: unit)
            content.columnDefinitions.append(c)
        }
        let dot = Grid()
        Grid.setColumn(texts, Int32(1))
        content.children.append(dot)
        content.children.append(texts)

        let choose = Button()
        e.plano(choose, fijo: selected ? e.transparente : nil)     // (el color lo pone la línea, con su botón)
        choose.content = content
        choose.padding = Thickness(left: 7, top: 5, right: 7, bottom: 5)
        AutomationProperties.setName(choose, tunnel.name)
        AutomationProperties.setAutomationId(choose, "Tunel_\(tunnel.name)")
        choose.click.addHandler { [weak self] _, _ in
            guard let self, !unsaved, self.baseline?.id != id else { return }
            self.leave { [weak self] in self?.pick(id); self?.build() }
        }

        let line = Grid()
        for unit in [GridUnitType.star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: unit)
            line.columnDefinitions.append(c)
        }
        line.background = selected ? e.pestana : e.transparente
        line.cornerRadius = EstiloMac.radio(6)
        line.children.append(choose)
        let toggle = Button()
        toggle.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            if self.stateOf(id).isRunning { self.onStop?(id) } else { self.onStart?(tunnel) }
        }
        toggle.margin = Thickness(left: 0, top: 0, right: 4, bottom: 0)
        Grid.setColumn(toggle, Int32(1))
        if !unsaved { line.children.append(toggle) }

        let paint = { [weak self] in
            guard let self else { return }
            let state = unsaved ? TunnelState.stopped : self.stateOf(id)
            dot.children.clear()
            dot.children.append(e.punto(self.color(state, e).color, diametro: 9, opacidad: state == .active ? 0.8 : 0, radio: 4))
            if case .failed(let why) = state { reason.text = why } else { reason.text = "" }
            reason.visibility = reason.text.isEmpty ? .collapsed : .visible
            let running = state.isRunning
            _ = e.vestirIcono(toggle, running ? Glifo.parar : Glifo.reproducir, ayuda: running ? L("Parar") : L("Iniciar"),
                              id: "Tunel_Iniciar_\(tunnel.name)", tinte: running ? e.mal : e.bien)
        }
        paint()
        rowPainters.append(paint)
        return line
    }

    // MARK: - formulario

    private func buildEditor() {
        let e = EstiloMac.actual
        editor.children.clear()

        let name = field(draft.name, id: "Tuneles_Nombre", width: 300) { $0.name = $1 }
        let kind = e.segmentos(Tunnel.Kind.allCases.map { ($0.rawValue, $0.title) }, draft.kind.rawValue,
                               id: "Tuneles_Tipo") { [weak self] value in
            guard let self, let k = Tunnel.Kind(rawValue: value), k != self.draft.kind else { return }
            self.draft.kind = k
            self.touched = true
            self.buildEditor()
            self.refresh()
        }
        let way = e.segmentos([("si", L("Sesión guardada")), ("no", L("Equipo"))], bySession ? "si" : "no",
                              id: "Tuneles_Por") { [weak self] value in
            guard let self, (value == "si") != self.bySession else { return }
            self.bySession = value == "si"
            self.draft.chooseBySession(self.bySession)
            self.touched = true
            self.buildEditor()
            self.refresh()
        }
        var rows: [FrameworkElement] = [e.fila(L("Nombre"), name), e.fila(L("Tipo"), kind), e.fila(L("Por"), way)]
        if bySession {
            rows.append(e.fila(L("Sesión"), sessionPicker()))
        } else {
            let server = field(draft.server, id: "Tuneles_Equipo", width: 300, hint: "tu.usuario@192.0.2.10:22") {
                $0.server = $1
            }
            let jump = field(draft.jump, id: "Tuneles_Saltos", width: 300, hint: L("bastion (opcional; varios, con comas)")) {
                $0.jump = $1
            }
            rows.append(e.fila(L("Equipo"), server))
            rows.append(e.fila(L("Saltos"), jump))
        }
        let listen = field(draft.listenAddress, id: "Tuneles_Escucha", width: 160, hint: draft.defaultListen) {
            $0.listenAddress = $1
        }
        let listenPort = field(String(draft.listenPort), id: "Tuneles_PuertoEscucha", width: 76) {
            $0.listenPort = Int($1.trimmingCharacters(in: .whitespaces)) ?? 0
        }
        rows.append(e.fila(draft.kind.listenLabel,
                           e.enLinea([listen, e.parrafo(":", apagado: true), listenPort], separacion: 6)))
        if draft.kind != .dynamic {
            let host = field(draft.targetHost, id: "Tuneles_Destino", width: 160, hint: "192.0.2.10") {
                $0.targetHost = $1
            }
            let port = field(String(draft.targetPort), id: "Tuneles_PuertoDestino", width: 76) {
                $0.targetPort = Int($1.trimmingCharacters(in: .whitespaces)) ?? 0
            }
            rows.append(e.fila(draft.kind.targetLabel,
                               e.enLinea([host, e.parrafo(":", apagado: true), port], separacion: 6)))
        }
        let exposed = ToggleSwitch()
        exposed.onContent = ""
        exposed.offContent = ""
        exposed.minWidth = 0
        exposed.isOn = draft.exposed
        exposed.toggled.addHandler { [weak self] sender, _ in
            guard let self, let s = sender as? ToggleSwitch, s.isOn != self.draft.exposed else { return }
            self.draft.exposed = s.isOn
            self.changed()
        }
        rows.append(e.fila(L("Permitir conexiones de otros equipos (escuchar fuera de loopback)"), exposed,
                           id: "Tuneles_Abierto"))
        e.apartado(nil, rows, en: editor)

        notes = StackPanel()
        notes.spacing = 6
        notes.margin = Thickness(left: 4, top: 0, right: 4, bottom: 0)
        editor.children.append(notes)
    }

    private func field(_ value: String, id: String, width: Double, hint: String = "",
                       _ set: @escaping (inout Tunnel, String) -> Void) -> TextBox {
        let box = TextBox()
        box.text = value
        box.placeholderText = hint
        box.width = width
        AutomationProperties.setAutomationId(box, id)
        box.textChanged.addHandler { [weak self] sender, _ in
            guard let self, let box = sender as? TextBox else { return }
            var next = self.draft
            set(&next, box.text)
            guard next != self.draft else { return }
            self.draft = next
            self.changed()
        }
        return box
    }

    private func sessionPicker() -> ComboBox {
        var names = [""] + sessionNames()
        let box = ComboBox()
        box.minWidth = 300
        for n in names { box.items.append(n.isEmpty ? L("(elige una)") : n) }
        if !draft.session.isEmpty, !names.contains(draft.session) {
            names.append(draft.session)
            box.items.append(L("\(draft.session) (no está en tus sesiones)"))
        }
        box.selectedIndex = Int32(names.firstIndex(of: draft.session) ?? 0)
        AutomationProperties.setAutomationId(box, "Tuneles_Sesion")
        box.selectionChanged.addHandler { [weak self] sender, _ in
            guard let self, let box = sender as? ComboBox, names.indices.contains(Int(box.selectedIndex)) else { return }
            let chosen = names[Int(box.selectedIndex)]
            guard chosen != self.draft.session else { return }
            self.draft.session = chosen
            self.changed()
        }
        return box
    }

    private func changed() {
        touched = true
        message = ""
        refresh()
    }

    private func drawNotes() {
        let e = EstiloMac.actual
        notes.children.clear()
        func line(_ text: String, _ color: SolidColorBrush, size: Double = 11) {
            let t = e.parrafo(text, tamano: size)
            t.foreground = color
            notes.children.append(t)
        }
        if let p = library.problem(saving: draft) { line("\u{2717} " + p, e.mal) }
        for w in draft.warnings { line(w.hasPrefix("\u{26A0}") ? w : "\u{26A0} " + w, e.aviso) }
        let state = baseline == nil ? TunnelState.stopped : stateOf(draft.id)
        line(state.text, color(state, e))
        line(draft.kind.help, e.apagado, size: 10.5)
    }

    private func drawButtons() {
        let e = EstiloMac.actual
        let running = baseline != nil && stateOf(draft.id).isRunning
        deleteButton.isEnabled = baseline != nil
        saveButton.isEnabled = dirty
        e.rotular(runButton, running ? L("Parar") : L("Iniciar"), glifo: running ? Glifo.parar : Glifo.reproducir,
                  papel: running ? .destructivo : .normal)
        runButton.isEnabled = running || library.problem(saving: draft) == nil
        ToolTipService.setToolTip(runButton, dirty ? L("Guarda los cambios y lo inicia") : L("Inicia el túnel"))
        drawStatus()
    }

    private func drawStatus() {
        let e = EstiloMac.actual
        statusText.text = message.isEmpty ? AppPaths.shown(TunnelLibrary.defaultURL.path) : message
        statusText.foreground = message.hasPrefix("\u{2717}") ? e.mal : e.apagado
    }

    // MARK: - acciones

    private func pick(_ id: Tunnel.ID?) {
        touched = false
        if let t = library.tunnel(id) {
            draft = t
            baseline = t
            bySession = !t.session.isEmpty
        } else {
            draft = library.blankTunnel(sessionNames: sessionNames())
            baseline = nil
            bySession = true
        }
    }

    private func duplicate() {
        leave { [weak self] in
            guard let self else { return }
            self.draft = self.library.duplicate(self.draft)
            self.baseline = nil
            self.touched = true
            self.build()
        }
    }

    private func runOrStop() {
        if baseline != nil, stateOf(draft.id).isRunning {
            onStop?(draft.id)
        } else if !dirty || save() {
            onStart?(draft)
        }
    }

    /// Guarda la lista con el túnel del editor. Uno en marcha sigue con lo de antes hasta pararlo e iniciarlo.
    @discardableResult private func save() -> Bool {
        if let p = library.problem(saving: draft) {
            setStatus("\u{2717} " + p)
            return false
        }
        let updated = library.saving(draft)
        guard store(updated) else { return false }
        let saved = updated.tunnel(draft.id) ?? draft
        draft = saved
        baseline = saved
        touched = false
        message = stateOf(saved.id).isRunning ? L("✓ Guardado: los cambios valen al pararlo e iniciarlo de nuevo")
                                              : L("✓ Túnel «\(saved.name)» guardado")
        refresh()
        return true
    }

    private func askRemove() {
        guard let t = baseline else { return }
        let detail = stateOf(t.id).isRunning ? L("Está en marcha: se para. Queda una copia en tuneles.json.anterior.")
                                             : L("Queda una copia en tuneles.json.anterior.")
        ask(L("¿Borrar el túnel «\(t.name)»?"), detail: detail, choices: [(L("Borrar"), .destructivo, { [weak self] in
            self?.remove(t)
        })])
    }

    private func remove(_ tunnel: Tunnel) {
        var updated = library
        updated.tunnels.removeAll { $0.id == tunnel.id }
        onStop?(tunnel.id)
        guard store(updated) else { return }
        onForget?(tunnel.id)
        message = L("✓ Borrado")
        pick(updated.tunnels.first?.id)
        build()
    }

    /// Con cambios sin guardar: guardar, descartar o quedarse (como el aviso del Mac, dentro del panel).
    private func leave(_ go: @escaping () -> Void) {
        guard touched, dirty else { go(); return }
        ask(L("El túnel «\(draft.name)» tiene cambios sin guardar"), detail: "", choices: [
            (L("Guardar"), .principal, { [weak self] in if self?.save() == true { go() } }),
            (L("Descartar"), .normal, { [weak self] in self?.touched = false; go() }),
        ])
    }

    private func ask(_ title: String, detail: String, choices: [(String, EstiloMac.Papel, () -> Void)]) {
        let e = EstiloMac.actual
        question.children.clear()
        question.children.append(EstiloMac.letra(title, tamano: 13, peso: 700, color: e.texto))
        if !detail.isEmpty { question.children.append(e.parrafo(detail, apagado: true)) }
        var buttons: [FrameworkElement] = [e.boton(L("Cancelar"), id: "Tuneles_Pregunta_Cancelar") { [weak self] in
            self?.question.visibility = .collapsed
        }]
        for (i, choice) in choices.enumerated() {
            buttons.append(e.boton(choice.0, id: "Tuneles_Pregunta_\(i)", papel: choice.1) { [weak self] in
                self?.question.visibility = .collapsed
                choice.2()
            })
        }
        let line = e.enLinea(buttons)
        line.horizontalAlignment = .right
        question.children.append(line)
        question.visibility = .visible
    }

    /// Deja `new` como la biblioteca (y, fuera de la demo, en tuneles.json). false si no se pudo guardar.
    private func store(_ new: TunnelLibrary) -> Bool {
        if persist {
            do { try new.save(setAsideUnusable: loadError != nil) } catch {
                ErrorLog.error("tuneles", "no se han podido guardar: \(error.localizedDescription)")
                setStatus("\u{2717} " + L("No se pueden guardar los t\u{00FA}neles: \(error.localizedDescription)"))
                return false
            }
            loadError = nil
        }
        library = new
        return true
    }
}
