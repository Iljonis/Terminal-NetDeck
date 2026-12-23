import Foundation
import NetDeckCore
import WinUI

/// Túneles SSH como la hoja `TunnelSheet` del Mac. Los datos son los de `TunnelLibrary` (tuneles.json); en la demo, sólo en
/// memoria. Lo que no es pintar está en `TunnelEditing` (núcleo). Arrancar y parar los ssh lo hace la ventana con
/// `TunnelManager`: el panel avisa por `onStart`, `onStop` y `onForget`. // no verificado en Windows
final class PanelTuneles {
    var library = TunnelLibrary()
    /// false en la demo: no se lee ni se escribe tuneles.json.
    var persist = true
    var sessionNames: () -> [String] = { [] }
    var stateOf: (Tunnel.ID) -> TunnelState = { _ in .stopped }
    var onStart: ((Tunnel) -> Void)?
    var onStop: ((Tunnel.ID) -> Void)?
    /// Los que se borran: se paran y se olvidan.
    var onForget: ((Tunnel.ID) -> Void)?
    var onClose: (() -> Void)?

    private let hoja = HojaConLista()
    private var draft = Tunnel(name: "tunel")
    /// Lo guardado del elegido (nil: nuevo, sin guardar).
    private var baseline: Tunnel?
    /// El nuevo recién hecho: sin tocar, no se pregunta por él.
    private var blank: Tunnel?
    private var bySession = true
    private var loadError: String?
    private var message = ""

    // (se hacen de nuevo cada vez que se abre, con el tema de entonces)
    private var form = StackPanel()
    private var notes = StackPanel()
    private var deleteButton = Button()
    private var saveButton: BotonNeon?
    private var startButton: BotonNeon?
    private var stopButton: BotonNeon?
    private var closeButton: BotonNeon?
    /// Cómo repintar el estado de cada fila de la lista sin rehacerla.
    private var rowPainters: [Tunnel.ID: () -> Void] = [:]

    var view: ScrollViewer { hoja.view }
    private var dirty: Bool { baseline != draft }
    private var state: TunnelState { baseline == nil ? .stopped : stateOf(draft.id) }

    // MARK: - lo que llama la ventana

    /// Al abrir el panel: lee tuneles.json y se pinta con el tema de ahora.
    func show() {
        message = ""
        if persist {
            let result = TunnelLibrary.load()
            library = result.library
            loadError = result.error
            if let error = result.error {
                ErrorLog.error("tuneles", error)
                message = "✗ " + error
            } else if !result.warnings.isEmpty {
                message = "✗ " + L("\(result.warnings.count) ignorados: ") + result.warnings.prefix(2).joined(separator: " · ")
            }
        }
        pick(library.tunnels.first?.id)
        build()
    }

    /// Cambios de estado de los túneles: sin rehacer el formulario (no se pierde lo que se está escribiendo) ni la lista
    /// (el botón que se está pulsando sería otro al soltar, y el clic se perdería).
    func stateChanged() {
        for paint in rowPainters.values { paint() }
        drawNotes()
        drawButtons()
    }

    func close() { leave { [weak self] in self?.onClose?() } }
    func saveDraft() { if dirty { save() } }

    // MARK: - armazón

    private func build() {
        let e = EstiloMac.actual
        deleteButton = e.botonIcono(Glifo.papelera, ayuda: L("Borrar…"), id: "Tuneles_Borrar") { [weak self] in self?.remove() }
        let tools = e.enLinea([
            e.botonIcono(Glifo.mas, ayuda: L("Nuevo"), id: "Tuneles_Nuevo") { [weak self] in
                self?.leave { [weak self] in self?.choose(nil) }
            },
            e.botonIcono(Glifo.duplicar, ayuda: L("Duplicar"), id: "Tuneles_Duplicar") { [weak self] in self?.duplicate() },
            deleteButton,
        ], separacion: 6)
        form = StackPanel()
        form.spacing = 18
        form.padding = Thickness(left: 18, top: 18, right: 18, bottom: 18)
        notes = StackPanel()
        notes.spacing = 6
        notes.margin = Thickness(left: 16, top: 0, right: 16, bottom: 12)

        let close = BotonNeon(L("Cerrar"), glifo: Glifo.cerrar, tinte: e.tema.accent, estilo: e, id: "Tuneles_Cerrar") { [weak self] in
            self?.close()
        }
        let save = BotonNeon(L("Guardar"), glifo: Glifo.hecho, tinte: e.tema.accent, estilo: e, id: "Tuneles_Guardar") { [weak self] in
            self?.save()
        }
        let stop = BotonNeon(L("Parar"), glifo: Glifo.parar, tinte: e.tema.bad, estilo: e, id: "Tuneles_Parar") { [weak self] in
            guard let self else { return }
            self.onStop?(self.draft.id)
        }
        let start = BotonNeon(L("Iniciar"), glifo: Glifo.reproducir, tinte: e.tema.good, estilo: e, id: "Tuneles_Iniciar") { [weak self] in
            guard let self, !self.dirty || self.save() else { return }
            self.onStart?(self.draft)
        }
        (closeButton, saveButton, stopButton, startButton) = (close, save, stop, start)
        hoja.montar(e, titulo: L("TÚNELES"), ancho: 260, barra: tools,
                    detalle: HojaConLista.enColumna([(HojaConLista.conScroll(form), true), (notes, false)]),
                    pie: [close.vista, save.vista, stop.vista, start.vista],
                    ruta: AppPaths.shown(TunnelLibrary.defaultURL.path), id: "Tuneles_Estado")
        buildForm()
        refresh()
    }

    /// Lo que cambia con cada tecla: la lista, el problema, el estado y los botones.
    private func refresh() {
        drawList()
        drawNotes()
        drawButtons()
        hoja.decir(message)
    }

    // MARK: - lista

    private func drawList() {
        let e = EstiloMac.actual
        hoja.contar(library.tunnels.count, sinGuardar: dirty)
        var parts: [HojaConLista.Parte] = library.tunnels.map { tunnel in
            .fila(clave: "\(tunnel.id)·\(tunnel.name)", tunnel.name, tunnel.summary, elegida: baseline?.id == tunnel.id) { [weak self] in
                self?.row(tunnel, e) ?? .init(id: "") {}
            }
        }
        if baseline == nil {
            parts.append(.fila(clave: "", draft.name, L("(nuevo, sin guardar)"), elegida: true) {
                .init(delante: e.punto(e.apagado.color, diametro: 9, opacidad: 0, radio: 4), id: "Tunel_nuevo") {}
            })
        }
        hoja.listar(parts)
    }

    private func color(_ state: TunnelState, _ e: EstiloMac) -> SolidColorBrush {
        switch state {
        case .stopped: e.apagado
        case .starting: e.acento                 // (el «warning» de algunos temas se confunde con el apagado)
        case .active: e.bien
        case .failed: e.mal
        }
    }

    private func dot(_ state: TunnelState, _ e: EstiloMac) -> Grid {
        e.punto(color(state, e).color, diametro: 9, opacidad: state == .active ? 0.8 : 0, radio: 4)
    }

    private func row(_ tunnel: Tunnel, _ e: EstiloMac) -> HojaConLista.Fila {
        let id = tunnel.id
        let light = Grid(), toggle = Button()
        let reason = e.parrafo("", tamano: 9.5)
        reason.foreground = e.mal
        reason.maxLines = 2
        toggle.click.addHandler { [weak self] _, _ in
            guard let self else { return }
            // (como está guardado ahora: la fila es la de siempre aunque el túnel haya cambiado)
            if self.stateOf(id).isRunning { self.onStop?(id) } else if let now = self.library.tunnel(id) { self.onStart?(now) }
        }
        let paint = { [weak self] in
            guard let self else { return }
            let state = self.stateOf(id), running = state.isRunning
            light.children.clear()
            light.children.append(self.dot(state, e))
            if case .failed(let why) = state { reason.text = why } else { reason.text = "" }
            reason.visibility = reason.text.isEmpty ? .collapsed : .visible
            e.vestirIcono(toggle, running ? Glifo.parar : Glifo.reproducir, ayuda: running ? L("Parar") : L("Iniciar"),
                          id: "Tunel_Iniciar_\(tunnel.name)", tinte: running ? e.mal : e.bien)
        }
        paint()
        rowPainters[id] = paint
        return .init(delante: light, detras: toggle, debajo: reason, conColor: [reason], id: "Tunel_\(tunnel.name)") { [weak self] in
            guard let self, self.baseline?.id != id else { return }
            self.leave { [weak self] in self?.choose(id) }
        }
    }

    // MARK: - formulario

    private func buildForm() {
        let e = EstiloMac.actual
        form.children.clear()
        let kind = Segmentos(e, Tunnel.Kind.allCases.map { ($0.rawValue, $0.title) }, draft.kind.rawValue,
                               id: "Tuneles_Tipo") { [weak self] value in
            guard let self, let kind = Tunnel.Kind(rawValue: value), kind != self.draft.kind else { return }
            self.draft.kind = kind
            self.rebuildForm()
        }.vista
        let way = Segmentos(e, [("si", L("Sesión guardada")), ("no", L("Equipo"))], bySession ? "si" : "no",
                              id: "Tuneles_Por") { [weak self] value in
            guard let self, (value == "si") != self.bySession else { return }
            self.bySession = value == "si"
            self.draft.chooseBySession(self.bySession)
            self.rebuildForm()
        }.vista
        var rows: [FrameworkElement] = [
            e.fila(L("Nombre"), field(draft.name, id: "Tuneles_Nombre", width: 320, hint: L("Nombre")) { $0.name = $1 }),
            e.fila(L("Tipo"), kind), e.fila(L("Por"), way),
        ]
        if bySession {
            rows.append(e.fila(L("Sesión"), sessionPicker(e)))
        } else {
            rows.append(e.fila(L("Equipo"), field(draft.server, id: "Tuneles_Equipo", width: 320,
                                                  hint: "tu.usuario@192.0.2.10:22") { $0.server = $1 }))
            rows.append(e.fila(L("Saltos"), field(draft.jump, id: "Tuneles_Saltos", width: 320,
                                                  hint: L("bastion (opcional; varios, con comas)")) { $0.jump = $1 }))
        }
        rows.append(e.fila(draft.kind.listenLabel, address(
            field(draft.listenAddress, id: "Tuneles_Escucha", width: 150, hint: draft.defaultListen) { $0.listenAddress = $1 },
            field(String(draft.listenPort), id: "Tuneles_PuertoEscucha", width: 70) { $0.listenPort = Self.port($1) }, e)))
        if draft.kind != .dynamic {
            rows.append(e.fila(draft.kind.targetLabel, address(
                field(draft.targetHost, id: "Tuneles_Destino", width: 150, hint: "192.0.2.10") { $0.targetHost = $1 },
                field(String(draft.targetPort), id: "Tuneles_PuertoDestino", width: 70) { $0.targetPort = Self.port($1) }, e)))
        }
        let exposed = e.interruptor(draft.exposed) { [weak self] on in self?.change { $0.exposed = on } }
        exposed.margin = EstiloMac.margenInterruptor
        rows.append(e.fila(L("Permitir conexiones de otros equipos (escuchar fuera de loopback)"),
                           exposed,
                           id: "Tuneles_Abierto"))
        e.apartado(nil, rows, en: form)
    }

    private func rebuildForm() {
        message = ""
        buildForm()
        refresh()
    }

    private static func port(_ text: String) -> Int { Int(text.trimmingCharacters(in: .whitespaces)) ?? 0 }

    private func address(_ host: TextBox, _ port: TextBox, _ e: EstiloMac) -> StackPanel {
        e.enLinea([host, e.parrafo(":", apagado: true), port], separacion: 6)
    }

    private func field(_ value: String, id: String, width: Double, hint: String = "",
                       _ set: @escaping (inout Tunnel, String) -> Void) -> TextBox {
        EstiloMac.actual.campo(value, indicacion: hint, id: id, ancho: width) { [weak self] text in
            self?.change { set(&$0, text) }
        }
    }

    private func sessionPicker(_ e: EstiloMac) -> Button {
        let names = sessionNames()
        var options: Desplegable.Opciones = [("", L("(elige una)"))] + names.map { ($0, $0) }
        if !draft.session.isEmpty, !names.contains(draft.session) {
            options.append((draft.session, L("\(draft.session) (no está en tus sesiones)")))
        }
        return e.desplegable(options, draft.session, nombre: L("Sesión"), id: "Tuneles_Sesion") { [weak self] name in
            self?.change { $0.session = name }
        }
    }

    private func change(_ edit: (inout Tunnel) -> Void) {
        let before = draft
        edit(&draft)
        guard draft != before else { return }
        message = ""
        refresh()
    }

    private func drawNotes() {
        let e = EstiloMac.actual
        notes.children.clear()
        func line(_ text: String, _ color: SolidColorBrush, size: Double = 11, lines: Int32 = 2) -> TextBlock {
            let t = e.parrafo(text, tamano: size)
            t.foreground = color
            t.maxLines = lines
            return t
        }
        if let p = library.problem(saving: draft) { notes.children.append(line("✗ " + p, e.mal)) }
        for w in draft.warnings { notes.children.append(line(w.hasPrefix("⚠") ? w : "⚠ " + w, e.aviso)) }
        let now = state
        let text = line(now.text, color(now, e), lines: 3)
        text.isTextSelectionEnabled = true
        text.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        notes.children.append(PiezasExplorador.enFila([(.auto, [dot(now, e)]), (.star, [text])]))
        notes.children.append(line(draft.kind.help, e.apagado, size: 10.5, lines: 0))
    }

    private func drawButtons() {
        let running = state.isRunning
        EstiloMac.activar(deleteButton, baseline != nil)
        saveButton?.activo = dirty
        saveButton?.encendido = dirty
        stopButton?.vista.visibility = running ? .visible : .collapsed
        startButton?.vista.visibility = running ? .collapsed : .visible
        startButton?.encendido = library.problem(saving: draft) == nil
        if let boton = startButton?.boton {
            ToolTipService.setToolTip(boton, dirty ? L("Guarda los cambios y lo inicia") : L("Inicia el túnel"))
        }
    }

    // MARK: - acciones

    private func pick(_ id: Tunnel.ID?) {
        baseline = library.tunnel(id)
        draft = baseline ?? library.blankTunnel(sessionNames: sessionNames())
        blank = baseline == nil ? draft : nil
        bySession = baseline.map { !$0.session.isEmpty } ?? true
    }

    private func choose(_ id: Tunnel.ID?) {
        pick(id)
        rebuildForm()
    }

    private func duplicate() {
        leave { [weak self] in
            guard let self else { return }
            self.draft = self.library.duplicate(self.draft)
            self.baseline = nil
            self.blank = nil
            self.rebuildForm()
        }
    }

    /// Con cambios sin guardar, pregunta antes de seguir.
    private func leave(_ go: @escaping () -> Void) {
        guard dirty, draft != blank else { return go() }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let title = L("El túnel «\(self.draft.name)» tiene cambios sin guardar")
            if await Pregunta.principal.dejar(title, id: "Tuneles_Pregunta", guardar: { self.save() }) { go() }
        }
    }

    /// Guarda la lista con el túnel del editor. Uno en marcha sigue con lo de antes hasta pararlo e iniciarlo.
    @discardableResult private func save() -> Bool {
        if let p = library.problem(saving: draft) { return fail(p) }
        let updated = library.saving(draft)
        if let error = store(updated) { return fail(error) }
        let saved = updated.tunnel(draft.id) ?? draft
        (draft, baseline, blank) = (saved, saved, nil)
        message = stateOf(saved.id).isRunning ? L("✓ Guardado: los cambios valen al pararlo e iniciarlo de nuevo")
                                              : L("✓ Túnel «\(saved.name)» guardado")
        refresh()
        return true
    }

    private func fail(_ why: String) -> Bool {
        message = "✗ " + why
        hoja.decir(message)
        return false
    }

    private func remove() {
        guard let tunnel = baseline else { return }
        let detail = state.isRunning ? L("Está en marcha: se para. Queda una copia en tuneles.json.anterior.")
                                     : L("Queda una copia en tuneles.json.anterior.")
        Task { @MainActor [weak self] in
            guard await Pregunta.principal.confirmar(L("¿Borrar el túnel «\(tunnel.name)»?"), detail, ok: L("Borrar"),
                                                     destructivo: true, id: "Tuneles_Pregunta"), let self else { return }
            var updated = self.library
            updated.tunnels.removeAll { $0.id == tunnel.id }
            if let error = self.store(updated) { return _ = self.fail(error) }
            self.onForget?(tunnel.id)
            self.pick(updated.tunnels.first?.id)
            self.rebuildForm()
            self.message = L("✓ Borrado")
            self.hoja.decir(self.message)
        }
    }

    /// Deja `new` como la biblioteca (y, fuera de la demo, en tuneles.json). El motivo, si no se pudo guardar.
    private func store(_ new: TunnelLibrary) -> String? {
        if persist {
            do { try new.save(setAsideUnusable: loadError != nil) } catch {
                ErrorLog.error("tuneles", "no se han podido guardar: \(error.localizedDescription)")
                return error.localizedDescription
            }
            loadError = nil
        }
        library = new
        return nil
    }
}
