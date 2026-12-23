import Foundation
import NetDeckCore
import WinUI

/// Editor de macros, como la hoja `MacroSheet` del Mac: la lista a la izquierda y los pasos de la elegida a la derecha. Lo
/// que no es pintar (paso nuevo, segundos, duplicar, validar) es de `MacroLibrary` y `MacroStep` en el núcleo; leer y
/// escribir macros.json, grabar y reproducir los hace la ventana. // no verificado en Windows
final class PanelMacros {
    /// (la biblioteca y, si no se ha leído bien, el motivo)
    var onLoad: () -> (library: MacroLibrary, problem: String?) = { (MacroLibrary(), nil) }
    /// El motivo, si no se ha podido guardar.
    var onStore: (MacroLibrary) -> String? = { _ in nil }
    /// Lo recién grabado, o lo que se reprodujo sin guardar: se recoge una vez.
    var takeDraft: () -> Macro? = { nil }
    var keepDraft: (Macro) -> Void = { _ in }
    /// (la macro tal como está, aunque no esté guardada; true = en MultiExec)
    var onPlay: ((Macro, Bool) -> Void)?
    /// Empieza o para la grabación.
    var onRecord: (() -> Void)?
    var isRecording: () -> Bool = { false }
    var onClose: (() -> Void)?
    /// La pestaña de «Reproducir aquí» (nil: ninguna) y si MultiExec está encendido.
    var activeTab: () -> String? = { nil }
    var multiExecOn: () -> Bool = { false }

    private let hoja = HojaConLista()
    private var library = MacroLibrary()
    private var draft = Macro(name: "macro")
    /// Lo guardado de la elegida (nil: nueva, sin guardar).
    private var baseline: Macro?
    /// La nueva recién hecha: sin tocar, no se pregunta por ella.
    private var blank: Macro?
    private var message = ""

    private var name = TextBox()
    private var confirm = ToggleSwitch()
    private var steps = StackPanel()
    private var warning = TextBlock()
    private var deleteButton = Button()
    /// El fondo de cada paso: rojo si no vale.
    private var stepBoxes: [(id: UUID, box: Border)] = []
    /// Los de «Añadir:» y los de abajo (hay que guardarlos: sus eventos los miran como `weak`).
    private var addButtons: [BotonNeon] = []
    private var footer: [BotonNeon] = []

    var view: ScrollViewer { hoja.view }
    private var dirty: Bool { baseline != draft }

    // MARK: - lo que llama la ventana

    func show() {
        let loaded = onLoad()
        library = loaded.library
        message = loaded.problem.map { "✗ " + $0 } ?? ""
        if let recorded = takeDraft() { edit(recorded) } else { pick(library.macros.first?.id) }
        build()
    }

    func close() { leave { [weak self] in self?.onClose?() } }
    func saveDraft() { if dirty { save() } }

    // MARK: - armazón

    private func build() {
        let e = EstiloMac.actual
        deleteButton = e.botonIcono(Glifo.papelera, ayuda: L("Borrar…"), id: "Macros_Borrar") { [weak self] in self?.remove() }
        let record = Button(), recording = isRecording()
        e.vestirIcono(record, "", figura: recording ? .parar : .grabar,
                      ayuda: recording ? L("Parar la grabación") : L("Grabar una macro en la pestaña activa"), id: "Macros_Grabar")
            .marcar(activo: recording)
        record.click.addHandler { [weak self] _, _ in self?.record() }
        let tools = PiezasExplorador.enFila([(.star, [e.enLinea([
            e.botonIcono(Glifo.mas, ayuda: L("Nueva"), id: "Macros_Nueva") { [weak self] in
                self?.leave { [weak self] in self?.choose(nil) }
            },
            e.botonIcono(Glifo.duplicar, ayuda: L("Duplicar"), id: "Macros_Duplicar") { [weak self] in self?.duplicate() },
            deleteButton,
        ], separacion: 6)]), (.auto, [record])])

        func neon(_ title: String, _ glyph: String, _ tint: RGB, _ id: String, _ action: @escaping (PanelMacros) -> Void) -> BotonNeon {
            BotonNeon(title, glifo: glyph, tinte: tint, estilo: e, id: id) { [weak self] in self.map(action) }
        }
        footer = [
            neon(L("Cerrar"), Glifo.cerrar, e.tema.accent, "Macros_Cerrar") { $0.close() },
            neon(L("Guardar"), Glifo.hecho, e.tema.accent, "Macros_Guardar") { $0.save() },
            neon(L("Reproducir aquí"), Glifo.reproducir, e.tema.good, "Macros_Reproducir") { $0.play(toAll: false) },
            neon(L("En MultiExec"), Glifo.multiExec, e.tema.warning, "Macros_MultiExec") { $0.play(toAll: true) },
        ]
        ToolTipService.setToolTip(footer[3].boton, L("En todas las pestañas de MultiExec que no se están autenticando"))
        var pie = footer.map { $0.vista as FrameworkElement }
        if let tab = activeTab() {
            let target = EstiloMac.letra(L("En «\(tab)»"), tamano: 10.5, color: e.apagado)
            target.maxWidth = 140
            ToolTipService.setToolTip(footer[2].boton, L("En «\(tab)»"))
            pie.insert(target, at: 2)
        }
        hoja.montar(e, titulo: L("MACROS"), ancho: 220, barra: tools, detalle: buildEditor(e), pie: pie,
                    ruta: AppPaths.shown(MacroLibrary.defaultURL.path), id: "Macros_Estado")
        drawSteps()
        refresh()
    }

    private func buildEditor(_ e: EstiloMac) -> Grid {
        name = e.campo(draft.name, indicacion: L("Nombre"), id: "Macros_Nombre", ancho: 300) { [weak self] text in
            self?.change { $0.name = text }
        }
        confirm = e.interruptor(draft.confirm) { [weak self] on in self?.change { $0.confirm = on } }
        AutomationProperties.setAutomationId(confirm, "Macros_Confirmar")
        AutomationProperties.setName(confirm, L("Confirmar antes de reproducir"))
        steps = StackPanel()
        steps.spacing = 4
        addButtons = MacroStep.Kind.allCases.map { kind in
            let b = BotonNeon(kind.title, glifo: Self.glyph(kind), tinte: e.tema.accent, estilo: e,
                              id: "Macros_Anadir_\(kind.rawValue)") { [weak self] in
                self?.changeSteps { $0.append(.blank(kind)) }
            }
            ToolTipService.setToolTip(b.boton, kind.help)
            return b
        }
        warning = e.parrafo("", tamano: 11)
        warning.maxLines = 2
        AutomationProperties.setAutomationId(warning, "Macros_Problema")
        let editor = HojaConLista.enColumna([
            (e.enLinea([name, e.parrafo(L("Confirmar antes de reproducir")), confirm], separacion: 12), false),
            (HojaConLista.conScroll(steps), true),
            (e.enLinea([e.parrafo(L("Añadir:"), tamano: 11, apagado: true)] + addButtons.map(\.vista)), false),
            (e.parrafo(Macro.editorHelp.joined(separator: "\n"), tamano: 10.5, apagado: true), false),
            (warning, false),
            (e.parrafo(L("Se para si el equipo da error, pagina o pide una contraseña (nunca la escribe). Esc, Ctrl+C o ■ la cortan."),
                       tamano: 10.5, apagado: true), false),
        ], separacion: 10)
        editor.margin = Thickness(left: 14, top: 14, right: 14, bottom: 14)
        return editor
    }

    private static func glyph(_ kind: MacroStep.Kind) -> String {
        switch kind {
        case .send: Glifo.intro
        case .prompt: Glifo.terminal
        case .text: Glifo.buscar
        case .pause: Glifo.pausa
        }
    }

    // MARK: - pintar

    /// Lo que cambia con cada tecla: la lista, el fondo de los pasos, el problema y los botones.
    private func refresh() {
        let e = EstiloMac.actual
        hoja.contar(library.macros.count, sinGuardar: dirty)
        var parts: [HojaConLista.Parte] = library.macros.map { m in
            .fila(clave: "\(m.id)·\(m.name)", m.name, L("\(m.lines.count) órdenes"), elegida: baseline?.id == m.id) {
                .init(Glifo.grabar, id: "Macro_\(m.name)") { [weak self] in
                    guard let self, self.baseline?.id != m.id else { return }
                    self.leave { [weak self] in self?.choose(m.id) }
                }
            }
        }
        if baseline == nil {
            parts.append(.fila(clave: "", draft.name, L("(nueva, sin guardar)"), elegida: true) { .init(Glifo.grabar, id: "Macro_nueva") {} })
        }
        hoja.listar(parts)
        for (id, box) in stepBoxes {
            let bad = draft.steps.first { $0.id == id }?.problem != nil
            box.background = EstiloMac.pincel(bad ? e.tema.bad : e.tema.panel, alfa: 0.25)
        }
        let problem = library.problem(saving: draft)
        if let problem {
            EstiloMac.poner("✗ " + problem, en: warning)
        } else if !draft.dangerousLines.isEmpty {
            EstiloMac.poner(L("⚠ Lleva órdenes peligrosas: se confirman antes de reproducirla (\(draft.dangerousLines.prefix(3).joined(separator: " · ")))"),
                            en: warning)
        }
        warning.foreground = problem == nil ? e.aviso : e.mal
        warning.visibility = problem == nil && draft.dangerousLines.isEmpty ? .collapsed : .visible
        EstiloMac.activar(deleteButton, baseline != nil)
        footer[1].activo = dirty
        footer[1].encendido = dirty
        footer[2].encendido = problem == nil && activeTab() != nil
        footer[3].encendido = problem == nil && multiExecOn()
        hoja.decir(message)
    }

    private func drawSteps() {
        let e = EstiloMac.actual
        steps.children.clear()
        stepBoxes = []
        guard !draft.steps.isEmpty else {
            let empty = EstiloMac.letra(L("Sin pasos: añade uno abajo o graba una macro (●)"), tamano: 11, color: e.apagado)
            empty.margin = Thickness(left: 8, top: 8, right: 8, bottom: 8)
            empty.horizontalAlignment = .center
            steps.children.append(empty)
            return
        }
        for (i, step) in draft.steps.enumerated() {
            let box = Border()
            box.child = stepRow(i, step, e)
            box.cornerRadius = EstiloMac.radio(6)
            box.padding = Thickness(left: 6, top: 3, right: 6, bottom: 3)
            steps.children.append(box)
            stepBoxes.append((step.id, box))
        }
    }

    /// Número, tipo, la orden o la expresión regular, los segundos y ↑ ↓ −. Los identificadores llevan la posición.
    private func stepRow(_ i: Int, _ step: MacroStep, _ e: EstiloMac) -> Grid {
        let id = "Macros_Paso\(i + 1)_", kind = step.kind
        let number = EstiloMac.letra("\(i + 1)", tamano: 10, peso: 700, color: e.apagado)
        number.width = 22
        number.textAlignment = .right
        let icon = EstiloMac.icono(Self.glyph(kind), tamano: 11, color: e.acento2)
        icon.width = 16
        icon.textAlignment = .center
        let title = EstiloMac.letra(kind.title, tamano: 11, peso: 600, color: e.texto)
        title.width = 104
        var middle: [FrameworkElement] = []
        if kind == .send || kind == .text {
            let field = e.campo(step.text, indicacion: kind == .send ? L("orden, p. ej. show ip interface brief") : L("regex, p. ej. ^\\[OK\\]"),
                                id: id + "Texto") { [weak self] text in self?.changeStep(step.id) { $0.text = text } }
            field.fontFamily = EstiloMac.fuenteMono
            middle.append(field)
        }
        var tail: [FrameworkElement] = []
        if kind != .send {
            // (con coma o punto; lo que no es un número queda fuera de rango y el paso muestra su problema)
            let seconds = e.campo(step.secondsText, id: id + "Segundos", ancho: 52) { [weak self] text in
                self?.changeStep(step.id) { $0.seconds = MacroStep.parseSeconds(text) ?? -1 }
            }
            tail = [EstiloMac.letra(kind == .pause ? L("dura") : L("máx."), tamano: 10, color: e.apagado), seconds,
                    EstiloMac.letra("s", tamano: 10, color: e.apagado)]
        }
        let up = e.botonIcono(Glifo.flechaArriba, ayuda: L("Subir"), id: id + "Subir") { [weak self] in
            self?.moveStep(step.id, by: -1)
        }
        let down = e.botonIcono(Glifo.flechaAbajo, ayuda: L("Bajar"), id: id + "Bajar") { [weak self] in
            self?.moveStep(step.id, by: 1)
        }
        let remove = e.botonIcono(Glifo.quitar, ayuda: L("Quitar"), id: id + "Quitar") { [weak self] in
            self?.changeSteps { $0.removeAll { $0.id == step.id } }
        }
        EstiloMac.activar(up, i > 0)
        EstiloMac.activar(down, i < draft.steps.count - 1)
        let g = PiezasExplorador.enFila([(.auto, [e.enLinea([number, icon, title])]), (.star, middle),
                                         (.auto, [e.enLinea(tail + [up, down, remove])])])
        g.columnSpacing = 8
        return g
    }

    // MARK: - borrador

    private func pick(_ id: Macro.ID?) {
        baseline = library.macro(id)
        draft = baseline ?? library.blankMacro()
        blank = baseline == nil ? draft : nil
    }

    /// Una sin guardar: grabada, duplicada o reproducida antes de guardarla.
    private func edit(_ macro: Macro) { (draft, baseline, blank) = (macro, nil, nil) }

    private func choose(_ id: Macro.ID?) {
        pick(id)
        message = ""
        redraw()
    }

    private func redraw() {
        name.text = draft.name
        confirm.isOn = draft.confirm
        drawSteps()
        refresh()
    }

    private func change(_ edit: (inout Macro) -> Void) {
        let before = draft
        edit(&draft)
        guard draft != before else { return }
        message = ""
        refresh()
    }

    private func changeStep(_ id: UUID, _ edit: (inout MacroStep) -> Void) {
        change { m in
            if let i = m.steps.firstIndex(where: { $0.id == id }) { edit(&m.steps[i]) }
        }
    }

    /// (añadir, quitar o mover: las filas se hacen de nuevo)
    private func changeSteps(_ edit: (inout [MacroStep]) -> Void) {
        edit(&draft.steps)
        message = ""
        drawSteps()
        refresh()
    }

    private func moveStep(_ id: UUID, by offset: Int) {
        guard let i = draft.steps.firstIndex(where: { $0.id == id }) else { return }
        draft.moveStep(i, by: offset)
        changeSteps { _ in }
    }

    // MARK: - acciones

    /// Con cambios sin guardar, pregunta antes de seguir.
    private func leave(_ go: @escaping () -> Void) {
        guard dirty, draft != blank else { return go() }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let title = L("La macro «\(self.draft.name)» tiene cambios sin guardar")
            if await Pregunta.principal.dejar(title, id: "Macros_Pregunta", guardar: { self.save() }) { go() }
        }
    }

    @discardableResult private func save() -> Bool {
        if let p = library.problem(saving: draft) { return fail(p) }
        let updated = library.saving(draft)
        guard let saved = updated.macro(draft.id) else { return false }
        if let error = onStore(updated) { return fail(error) }
        library = updated
        (draft, baseline, blank) = (saved, saved, nil)
        message = L("✓ Macro «\(saved.name)» guardada")
        refresh()
        return true
    }

    private func fail(_ why: String) -> Bool {
        message = "✗ " + why
        hoja.decir(message)
        return false
    }

    private func duplicate() {
        leave { [weak self] in
            guard let self else { return }
            self.edit(self.library.duplicate(self.draft))
            self.redraw()
        }
    }

    private func remove() {
        guard let macro = baseline else { return }
        Task { @MainActor [weak self] in
            guard await Pregunta.principal.confirmar(L("¿Borrar la macro «\(macro.name)»?"), L("Queda una copia en macros.json.anterior."),
                                                     ok: L("Borrar"), destructivo: true, id: "Macros_Pregunta"), let self else { return }
            var updated = self.library
            updated.macros.removeAll { $0.id == macro.id }
            if let error = self.onStore(updated) { return _ = self.fail(error) }
            self.library = updated
            self.choose(updated.macros.first?.id)
            self.message = L("✓ Borrada")
            self.hoja.decir(self.message)
        }
    }

    private func record() {
        guard !isRecording() else {
            onRecord?()
            if let recorded = takeDraft() { edit(recorded) }
            return build()
        }
        leave { [weak self] in
            guard let self else { return }
            self.onRecord?()
            if self.isRecording() { self.onClose?() }
        }
    }

    /// Se reproduce tal como está (aunque no esté guardada): el borrador sigue disponible si se cancela la confirmación.
    private func play(toAll: Bool) {
        if dirty { keepDraft(draft) }
        onPlay?(draft, toAll)
    }
}
