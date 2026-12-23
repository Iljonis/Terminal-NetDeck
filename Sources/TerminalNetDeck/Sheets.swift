import NetDeckCore
import SwiftUI
import UniformTypeIdentifiers

/// Conexión rápida o acceso directo de salto: «equipo» (alias o usuario@equipo[:puerto]) por «salto» (opcional).
struct ConnectSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Stored private var device = ""
    @Stored private var jump = ""
    @Stored private var user = ""
    @Stored private var transport = SessionProfile.Transport.ssh

    var body: some View {
        Form {
            LabeledContent(L("Equipo")) { TextField("", text: $device, prompt: Text(L("192.0.2.5 · admin@core-01 · core-01:2222"))).frame(maxWidth: 380) }
            ThemedPicker(L("Salto"), selection: $jump) { o in
                o.append(("", L("Directo")))
                for x in model.sessions.profiles { o.append((x.name, x.displayName)) }
            }
            LabeledContent(L("Usuario")) { TextField("", text: $user, prompt: Text(L("(el del equipo o el de la sesión)"))).frame(maxWidth: 380) }
            ThemedSegmented(L("Protocolo"), selection: $transport) { o in
                for x in [SessionProfile.Transport.ssh, .telnet] { o.append((x, x.rawValue)) }
            }
        }
        .formStyle(.themed)
        .frame(width: 440)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L("Cancelar")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(L("Conectar")) {
                    connect()
                    dismiss()
                }
                .disabled(Endpoint(parsing: device) == nil)
            }
        }
    }

    private func connect() {
        let u = user.isEmpty ? nil : user
        if !jump.isEmpty {
            model.jump(to: device, via: jump, user: u, transport: transport)
        } else if let p = model.sessions.profile(named: device) {
            model.open(p)
        } else if var e = Endpoint(parsing: device) {
            if e.user == nil { e.user = u }
            model.open(ConnectionRoute(title: e.host, target: e, transport: transport))
        }
    }
}

/// Pegado seguro: línea a línea esperando al prompt; las peligrosas hay que confirmarlas antes de empezar.
struct PasteSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Stored private var text = NSPasteboard.general.string(forType: .string) ?? ""
    @Stored private var toAll = false
    @Stored private var confirmDangerous = false

    var body: some View {
        let dangerous = PasteRules.dangerousLines(in: text)
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Una a una, esperando al equipo. Se para si da error, si pagina o con Esc."))
                .font(.callout).foregroundStyle(.secondary)
            TextEditor(text: $text).themedEditor()
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 220)
            if !dangerous.isEmpty {
                Toggle(L("Confirmo \(dangerous.count) peligrosa(s): \(dangerous.prefix(3).joined(separator: " · "))"),
                       isOn: $confirmDangerous)
                    .foregroundStyle(.red)
            }
            Toggle(L("A todas las pestañas (MultiExec)"), isOn: $toAll)
            HStack {
                Spacer()
                Button(L("Cancelar")) { dismiss() }
                Button(L("Enviar \(PasteRules.lines(of: text).count) líneas")) {
                    let (t, all, ok) = (text, toAll, confirmDangerous)
                    dismiss()
                    Task { await model.automation.paste(t, allowDangerous: ok, toAll: all) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(PasteRules.lines(of: text).isEmpty || (!dangerous.isEmpty && !confirmDangerous))
            }
        }
        .padding()
        .frame(width: 560)
        .onAppear {
            // (desde la revisión del pegado: su texto, y a todas si iba con MultiExec)
            guard let d = model.pasteDraft else { return }
            model.pasteDraft = nil
            text = d.text
            toAll = d.toAll
        }
    }
}

/// Revisar antes de pegar (⌘V, «Pegar», clic derecho; Ajustes → Terminal → Pegar): el texto entero, las peligrosas con ⚠
/// y a dónde va. Sólo pregunta: «Pegar» lo pega entero y de golpe, como siempre; «Cancelar» (Esc), nada. Intro pega sólo
/// sin peligrosas: con alguna, hace falta el clic (como `AlertKeys`). Es una hoja: le quita el teclado al terminal, así
/// que ni ese Intro ni ese Esc llegan al equipo ni a MultiExec (y hasta que lo toma, `AppModel.userInput` lo descarta).
struct PasteReviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    /// Lo que se revisa, ya mirado (`AppModel.reviewPaste`): copiado al abrir, para que al cerrar, con
    /// `model.pendingPaste` ya vacío, la hoja no se quede en blanco; al día si cambia a cuántas pestañas va.
    @Stored private var p: PendingPaste?
    init(paste: PendingPaste?) {
        _p = Stored(initialValue: paste)
    }

    var body: some View {
        let r = p?.review
        let count = r?.count ?? 0, dangerous = r?.dangerous.count ?? 0
        let tabs = p?.tabs ?? 1
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: dangerous == 0 ? "doc.on.clipboard" : "exclamationmark.triangle.fill")
                    .foregroundStyle(SwiftUI.Color(dangerous == 0 ? t.accent : t.warning))
                    .accessibilityHidden(true)
                Text(count == 1 ? L("¿Pegar 1 línea?") : L("¿Pegar \(String(count)) líneas?")).font(t.ui(14, .bold))
                Spacer()
                Text(p.map { $0.tabs > 1 ? L("En \(String($0.tabs)) pestañas a la vez (MultiExec)") : L("En «\($0.tabTitle)»") } ?? "")
                    .font(t.ui(12)).foregroundStyle(SwiftUI.Color(tabs > 1 ? t.warning : t.dim))
                    .lineLimit(1).truncationMode(.middle)
            }
            PastedText(review: r, font: Fonts.terminal(family: Fonts.firstInstalled(t.fonts), size: 12),
                       color: NSColor(t.text), warning: NSColor(t.warning),
                       onReturn: dangerous == 0 ? { model.acceptPaste() } : nil,
                       onEscape: { model.closePasteReview() })
                .themedEditor()
                .frame(height: min(360, max(120, CGFloat(r?.rows.count ?? 0) * 15 + 16)))
            if dangerous > 0 {
                Text(L("⚠ Lleva \(String(dangerous)) orden(es) peligrosa(s): revísalas antes de pegar"))
                    .font(t.ui(12, .bold)).foregroundStyle(SwiftUI.Color(t.warning))
            }
            if p?.moved == true {
                Text(L("⚠ Ahora va a \(String(tabs)) pestaña(s): no se ha pegado. Revísalo y vuelve a pulsar «Pegar»."))
                    .font(t.ui(12, .bold)).foregroundStyle(SwiftUI.Color(t.warning))
            }
            Text(L("Se pega entero y de golpe, como siempre. «Pegado seguro…» lo envía línea a línea esperando al equipo."))
                .font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim))
            HStack(spacing: 8) {
                NeonButton(title: L("Pegado seguro…"), icon: "list.bullet", tint: t.dim) { model.safePastePending() }
                    .help(L("Una a una, esperando al equipo. Se para si da error, si pagina o con Esc."))
                Spacer()
                NeonButton(title: L("Cancelar"), icon: "xmark", tint: t.dim) { model.closePasteReview() }
                    .keyboardShortcut(.cancelAction)
                // (con peligrosas, Intro no pega: el botón es destructivo y sin atajo, como en `ThemedAlert`)
                if dangerous > 0 {
                    NeonButton(title: L("Pegar"), icon: "exclamationmark.triangle", tint: t.bad, role: .destructive) { model.acceptPaste() }
                } else {
                    NeonButton(title: L("Pegar"), icon: "checkmark", tint: t.accent, active: true) { model.acceptPaste() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding()
        .frame(width: 620)
        .onChange(of: model.pendingPaste) { _, n in if let n { p = n } }
        .onDisappear { if model.sheet != .pasteReview, model.pendingPaste != nil { model.closePasteReview() } }
    }
}

/// El texto pegado, de sólo lectura (`NSTextView`): se puede seleccionar, copiar (⌘C) y buscar (⌘F), y VoiceOver lo lee
/// entero. Sin ajuste de línea; las peligrosas, en el color de aviso y con ⚠ en una columna aparte (`WarningRuler`,
/// fuera del texto: ⌘C copia las líneas tal cual, sin marcas ni sangría), y los caracteres de control, a la vista.
/// Se monta una vez (una configuración entera puede tener miles de líneas) y sólo se rehace si cambia el texto.
private struct PastedText: NSViewRepresentable {
    let review: PasteReview?
    let font: NSFont
    let color: NSColor
    let warning: NSColor
    /// Intro y Esc con el texto seleccionado: los de los botones (nil = Intro no hace nada, como en la hoja).
    let onReturn: (() -> Void)?
    let onEscape: () -> Void

    final class Coordinator { var shown: PasteReview? }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        let v = ReadOnlyTextView(frame: .zero)
        v.isEditable = false
        v.isSelectable = true
        v.drawsBackground = false
        v.usesFindBar = true
        v.isIncrementalSearchingEnabled = true
        v.textContainerInset = NSSize(width: 2, height: 4)
        // (sin ajuste de línea: cada una entera, con barra horizontal)
        v.isHorizontallyResizable = true
        v.isVerticallyResizable = true
        v.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        v.autoresizingMask = [.width, .height]
        v.textContainer?.widthTracksTextView = false
        v.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        v.setAccessibilityLabel(L("Texto que se va a pegar"))
        scroll.documentView = v
        let ruler = WarningRuler(scrollView: scroll, orientation: .verticalRuler)
        ruler.clientView = v
        scroll.verticalRulerView = ruler
        scroll.hasVerticalRuler = true
        scroll.rulersVisible = true
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let v = scroll.documentView as? ReadOnlyTextView else { return }
        v.onReturn = onReturn
        v.onEscape = onEscape
        guard context.coordinator.shown != review else { return }
        context.coordinator.shown = review
        let (text, marks) = attributed()
        v.textStorage?.setAttributedString(text)
        if let ruler = scroll.verticalRulerView as? WarningRuler {
            ruler.marks = marks
            ruler.color = warning
            ruler.needsDisplay = true
        }
        // (VoiceOver: sin el ⚠ en el texto, qué líneas son)
        let lines = review?.dangerous.map { String($0 + 1) }.joined(separator: ", ") ?? ""
        v.setAccessibilityHelp(lines.isEmpty ? nil : L("Órdenes peligrosas en las líneas \(lines)"))
    }

    /// El texto y dónde empieza cada línea peligrosa (para su ⚠ en la regla).
    private func attributed() -> (NSAttributedString, [Int]) {
        let out = NSMutableAttributedString()
        guard let review else { return (out, []) }
        let normal: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let bad: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: warning]
        let dangerous = Set(review.dangerous)
        var marks: [Int] = []
        for (i, row) in review.rows.enumerated() {
            let d = dangerous.contains(i)
            if d { marks.append(out.length) }
            // (los caracteres de control, a la vista: «ls␈␈reboot» no es lo que parece)
            out.append(NSAttributedString(string: PasteRules.visible(row) + (i < review.rows.count - 1 ? "\n" : ""),
                                          attributes: d ? bad : normal))
        }
        return (out, marks)
    }
}

/// La columna de los ⚠ de `PastedText`, a la izquierda y quieta al desplazarse en horizontal: una regla de la vista y
/// no una sangría en el texto, para que lo que se copia sea lo pegado.
private final class WarningRuler: NSRulerView {
    /// Dónde empieza (en el texto) cada línea peligrosa.
    var marks: [Int] = []
    var color = NSColor.systemOrange

    override init(scrollView: NSScrollView?, orientation: NSRulerView.Orientation) {
        super.init(scrollView: scrollView, orientation: orientation)
        ruleThickness = 18
        reservedThicknessForMarkers = 0
        reservedThicknessForAccessoryView = 0
        // (al desplazarse en vertical, los ⚠ con sus líneas)
        if let clip = scrollView?.contentView {
            clip.postsBoundsChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: clip)
        }
        setAccessibilityElement(false)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) no se usa") }

    @objc private func scrolled() { needsDisplay = true }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let v = clientView as? NSTextView, let lm = v.layoutManager, let tc = v.textContainer else { return }
        let length = v.textStorage?.length ?? 0
        let font = NSFont.systemFont(ofSize: 11, weight: .semibold)
        let mark = NSAttributedString(string: "⚠", attributes: [.font: font, .foregroundColor: color])
        let size = mark.size()
        lm.ensureLayout(for: tc)
        for start in marks where start < length {
            let glyph = lm.glyphIndexForCharacter(at: start)
            var line = lm.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
            line.origin.y += v.textContainerOrigin.y
            let r = convert(line, from: v)
            guard r.intersects(dirtyRect) else { continue }
            mark.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: r.midY - size.height / 2))
        }
    }
}

/// El `NSTextView` de `PastedText`: no toma el teclado al abrir la hoja (sólo con un clic en él o con ⌘F), e Intro y Esc
/// no se los queda (un texto de sólo lectura pitaría y Esc sería «completar»): van a los botones.
private final class ReadOnlyTextView: NSTextView {
    var onReturn: (() -> Void)?
    var onEscape: (() -> Void)?
    private var wantsFocus = false

    override var acceptsFirstResponder: Bool {
        guard window?.firstResponder !== self, !wantsFocus else { return true }
        guard let e = NSApp.currentEvent, e.type == .leftMouseDown, e.window === window else { return false }
        return true
    }

    override func keyDown(with e: NSEvent) {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        switch (e.keyCode, mods.isEmpty) {
        case (36, true), (76, true): onReturn?()                     // Intro y el del teclado numérico
        case (53, true): onEscape?()                                 // Esc
        default: super.keyDown(with: e)
        }
    }

    /// ⌘F y ⌘G desde cualquier sitio de la hoja (el «Buscar» del menú es el de la salida del terminal y está apagado).
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        let action: NSTextFinder.Action? = switch (e.charactersIgnoringModifiers?.lowercased(), mods) {
        case ("f", [.command]): .showFindInterface
        case ("g", [.command]): .nextMatch
        case ("g", [.command, .shift]): .previousMatch
        default: nil
        }
        guard let action, e.window === window else { return super.performKeyEquivalent(with: e) }
        wantsFocus = true
        window?.makeFirstResponder(self)
        let item = NSMenuItem()
        item.tag = action.rawValue
        performTextFinderAction(item)
        return true
    }
}

/// Lista por salto: cada equipo en su pestaña a través del salto, con reintentos controlados. Las listas se guardan
/// con nombre (listas.json, sin contraseñas: sólo el nombre de la del Llavero). Como hoja (⇧⌘L) o dentro de Ajustes
/// (`embedded`: las listas a la izquierda). Lo que se edita y lo que se puede hacer con ello, en `ListDraft` (núcleo).
struct ListSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    var embedded = false
    @Stored private var draft = ListDraft()
    @Stored private var creatingCredential = false
    @Stored private var loaded = false
    /// Quién pone el aviso de cambios sin guardar en Ajustes (`AppModel.settingsLeave`).
    @Stored private var token = UUID()

    private var host: ListDraft.Host {
        .init(load: { try ListLibrary(contentsOf: ListLibrary.defaultURL) }, store: { try $0.save() }, sessions: { model.sessions },
              credentials: { model.keychainAccounts }, ask: .alert,
              finish: { if embedded { model.showSettings = false } else { dismiss() } },
              run: { list in Task { await model.automation.run(list) } })
    }

    var body: some View {
        Group { if embedded { manager } else { sheet } }
            .sheet(isPresented: $creatingCredential) {
                CredentialEditorSheet(.init(namedOnly: true, askUser: false)) { ref, result in
                    draft.form.credential = ref.account
                    draft.message = result
                }
            }
            .onAppear {
                if embedded { model.settingsLeave = (token, { draft.dirty }, { await draft.leave(host) }) }
                guard !loaded else { return }
                loaded = true
                draft.load(host)
            }
            .onDisappear {
                if model.settingsLeave?.owner == token { model.settingsLeave = nil }
            }
    }

    private var sheet: some View {
        form(picker: true)
            .frame(width: 520)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancelar")) { Task { if await draft.leave(host) { dismiss() } } }
                }
                ToolbarItem {
                    Button(L("Guardar lista")) { draft.save(host) }.disabled(!draft.hasName)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Abrir")) { draft.open(host, embedded: false) }.disabled(!draft.canOpen)
                }
            }
    }

    /// En Ajustes: las listas a la izquierda (como el gestor de sesiones) y la elegida a la derecha.
    private var manager: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                lists.frame(width: 250)
                NeonLine(vertical: true, color: t.panel)
                form(picker: false).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            NeonLine(color: t.panel)
            HStack(spacing: 10) {
                Text(draft.message.isEmpty ? AppPaths.tilde(ListLibrary.defaultURL.path) : draft.message)
                    .font(t.ui(11)).foregroundStyle(SwiftUI.Color(draft.message.hasPrefix("✗") ? t.bad : t.dim)).lineLimit(2)
                Spacer()
                NeonButton(title: L("Guardar lista"), icon: "checkmark", active: draft.dirty) { draft.save(host) }
                    .disabled(!draft.dirty || !draft.hasName)
                    .keyboardShortcut("s")
                NeonButton(title: L("Abrir"), icon: "bolt.horizontal.fill", tint: t.good) { draft.open(host, embedded: true) }
                    .disabled(!draft.canOpen)
                    .help(L("Cada equipo en su pestaña por el salto (tal como está, sin guardar)"))
            }
            .padding(.horizontal, 16)
            .frame(height: 56)
            .background(SwiftUI.Color(t.bar))
        }
        .background(SwiftUI.Color(t.background))
    }

    private var lists: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L("LISTAS")).font(t.ui(13, .heavy)).tracking(3).foregroundStyle(SwiftUI.Color(t.accent))
                Text("\(draft.library.lists.count)").font(t.ui(10)).foregroundStyle(SwiftUI.Color(t.dim))
                Spacer()
                if draft.dirty { Text(L("● sin guardar")).font(t.ui(10, .bold)).foregroundStyle(SwiftUI.Color(t.warning)) }
            }
            .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 8)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(draft.library.lists) { l in
                        listRow(l.name, detail: l.summary, on: draft.selected == l.id) { draft.choose(l.id, host) }
                            .themedContextMenu {
                                Button(L("Duplicar")) { draft.perform(.duplicate, on: l.id, host) }
                                Button(L("Renombrar…")) { draft.perform(.rename, on: l.id, host) }
                                MenuDivider()
                                Button(L("Borrar…")) { draft.perform(.remove, on: l.id, host) }
                            }
                    }
                    if draft.selected == nil {
                        let new = L("(nueva, sin guardar)")
                        listRow(draft.form.name.isEmpty ? new : draft.form.name, detail: new, on: true) {}
                    }
                    if draft.library.lists.isEmpty {
                        Text(L("Pon los equipos, el salto y «Guardar lista»"))
                            .font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim)).padding(8)
                    }
                }
                .padding(.horizontal, 8)
            }
            NeonLine(color: t.panel)
            HStack(spacing: 6) {
                IconButton(icon: "plus", help: L("Nueva")) { draft.choose(nil, host) }
                IconButton(icon: "plus.square.on.square", help: L("Duplicar")) { draft.perform(.duplicate, host) }
                    .disabled(draft.selected == nil)
                IconButton(icon: "pencil", help: L("Renombrar…")) { draft.perform(.rename, host) }.disabled(draft.selected == nil)
                IconButton(icon: "trash", help: L("Borrar…")) { draft.perform(.remove, host) }.disabled(draft.selected == nil)
                Spacer()
                IconButton(icon: "square.and.arrow.down", help: L("Importar equipos de un .txt/.csv…")) { importFile() }
            }
            .padding(8)
        }
        .background(SwiftUI.Color(t.bar))
    }

    private func listRow(_ title: String, detail: String, on: Bool, tap: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 10)).foregroundStyle(SwiftUI.Color(on ? t.onTab : t.accent2)).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(t.ui(12, .semibold)).lineLimit(1)
                Text(detail).font(t.ui(9.5)).opacity(0.7).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(SwiftUI.Color(on ? t.onTab : t.text))
        .padding(.vertical, 5).padding(.horizontal, 7)
        .background(RoundedRectangle(cornerRadius: 6).fill(on ? SwiftUI.Color(t.tab) : SwiftUI.Color.clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: tap)
    }

    /// El formulario de la lista; en la hoja, con el selector de listas guardadas arriba (en Ajustes van a la izquierda).
    private func form(picker: Bool) -> some View {
        Form {
            if picker {
                Section {
                    HStack {
                        ThemedPicker(L("Lista guardada"), selection: Binding(get: { draft.selected }, set: { draft.choose($0, host) }),
                                     options: draft.options)
                        ThemedMenu {
                            Button(L("Nueva")) { draft.choose(nil, host) }
                            Button(L("Duplicar")) { draft.perform(.duplicate, host) }.disabled(draft.selected == nil)
                            Button(L("Renombrar…")) { draft.perform(.rename, host) }.disabled(draft.selected == nil)
                            Button(L("Importar equipos de un .txt/.csv…")) { importFile() }
                            MenuDivider()
                            Button(L("Borrar…"), role: .destructive) { draft.perform(.remove, host) }.disabled(draft.selected == nil)
                        } label: { Image(systemName: "ellipsis.circle") }.fixedSize()
                    }
                }
            }
            LabeledContent(L("Nombre")) { TextField("", text: $draft.form.name, prompt: Text(L("Nombre"))).frame(maxWidth: 380) }
            ThemedPicker(L("Salto"), selection: $draft.form.jump, options: draft.jumpOptions(model.sessions))
            LabeledContent(L("Usuario en los equipos")) {
                TextField("", text: $draft.form.user, prompt: Text(L("tu.usuario"))).frame(maxWidth: 380)
            }
            HStack {
                ThemedPicker(L("Contraseña"), selection: $draft.form.credential, options: draft.credentialOptions(model.keychainAccounts))
                Button(L("Nueva…")) { creatingCredential = true }
                    .help(L("Guardar una contraseña nueva en el Llavero y usarla en esta lista"))
            }
            TextEditor(text: $draft.form.devices).themedEditor()
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: embedded ? 220 : 140)
            Text(draft.devicesNote).font(.caption).foregroundStyle(.secondary)
            if let rejected = draft.rejectedNote { Text(rejected).font(.caption).foregroundStyle(.orange) }
            if picker, !draft.message.isEmpty { Text(draft.message).font(.caption) }
        }
        .formStyle(.themed)
        .scrollContentBackground(.hidden)
    }

    private func importFile() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.plainText, .commaSeparatedText, .tabSeparatedText, .text]
        if p.runModal() == .OK, let u = p.url { draft.importDevices(from: u) }
    }
}
