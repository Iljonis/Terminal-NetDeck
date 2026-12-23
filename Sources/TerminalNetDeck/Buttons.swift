import AppKit
import NetDeckCore
import SwiftUI

/// La barra de botones de NetDeck (estilo SecureCRT): ☰ Grupo y sus botones, o todos en fila. Clic = en la pestaña
/// activa (o en todas las de MultiExec). Colores por modo, como NetDeck.
struct ButtonBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Stored private var drag = RowDrag<CommandButton.ID>()

    var body: some View {
        let file = model.buttons
        let grouped = model.settings.buttonBarGrouped
        let shown = grouped ? file.buttons.filter { $0.group == model.settings.buttonGroup } : file.buttons
        HStack(spacing: 6) {
            if grouped, !file.groups.isEmpty {
                ThemedMenu {
                    ForEach(file.groups, id: \.self) { g in
                        Button(g) { model.settings.buttonGroup = g }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "line.3.horizontal")
                        Text(model.settings.buttonGroup).font(t.ui(11, .bold)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                    }
                    .foregroundStyle(SwiftUI.Color(t.onTab))
                    .padding(.horizontal, 9)
                    .frame(height: 22)
                    .background(RoundedRectangle(cornerRadius: t.neon ? 3 : 6).fill(SwiftUI.Color(t.tab)))
                }.fixedSize()
                .help(L("Cambiar de grupo de botones"))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    // arrastrar un botón lo cambia de sitio (en fila, también de categoría); se guarda al soltar
                    // (por sus ids: `CommandButton` se compara sin el id y, al recargar el archivo, SwiftUI se quedaría con
                    // los de antes)
                    ForEach(shown.map(\.id), id: \.self) { id in
                        if let b = shown.first(where: { $0.id == id }) {
                            CommandChip(button: b)
                                .snapshotFrame(id == shown.first?.id ? "boton:0" : "boton:\(id)")
                                .reorderable(id, in: drag, order: { order(grouped) },
                                             move: { model.moveButton($0, onto: $1) }, end: { model.saveButtonOrder() })
                        }
                    }
                    if shown.isEmpty {
                        Text(L("Aquí puedes tener órdenes a un clic (por ejemplo, «show interfaces»). Pulsa ✎ para crear una.")).font(t.ui(10.5)).foregroundStyle(SwiftUI.Color(t.dim))
                    }
                }
                .padding(.vertical, 4)
                .coordinateSpace(.named(drag.space))
            }
            .keepsWindowStill(model, "botones")
            IconButton(icon: "pencil", help: L("Editar los botones")) { model.openSettings("botones") }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(SwiftUI.Color(t.bar))
        .overlay(alignment: model.settings.buttonBar == "abajo" ? .top : .bottom) { NeonLine(color: t.panel) }
    }

    /// Los botones que se ven, en su orden de ahora (mientras se arrastra cambia).
    private func order(_ grouped: Bool) -> [CommandButton.ID] {
        model.buttons.buttons.filter { !grouped || $0.group == model.settings.buttonGroup }.map(\.id)
    }
}

struct CommandChip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    let button: CommandButton
    @Stored private var hover = false

    var body: some View {
        let tint = button.tint(in: t)
        let c = SwiftUI.Color(tint)
        Button { model.automation.run(button) } label: {
            HStack(spacing: 5) {
                Text(button.name).font(t.ui(11, .semibold)).lineLimit(1)
                if let k = button.hotkey {
                    Text(k).font(t.ui(8.5, .bold)).opacity(0.75)
                        .padding(.horizontal, 3)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(c.opacity(0.5)))
                }
            }
            .foregroundStyle(hover ? SwiftUI.Color(tint.readable) : c)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: t.neon ? 3 : 6).fill(hover ? c : SwiftUI.Color(t.panel).opacity(0.55)))
            .overlay(RoundedRectangle(cornerRadius: t.neon ? 3 : 6).strokeBorder(c.opacity(hover ? 1 : 0.35)))
            .shadow(color: c.opacity(hover ? 0.5 : 0), radius: t.glow(5))
            .contentShape(Rectangle())
            .animation(Motion.hover, value: hover)
        }
        // (se encoge un poco al pulsar: la orden sale al soltar, como siempre, pero se ve que el clic ha entrado)
        .buttonStyle(PressScaleStyle())
        .onHover { hover = $0 }
        .help("\(button.mode.title): \(helpText)"
              + (model.multiExecOn ? L(" · en todas (MultiExec)") : ""))
        .themedContextMenu {
            Button(L("Editar…")) {
                model.buttonToEdit = button
                model.openSettings("botones")
            }
            if !button.mode.isPassword, button.mode != .login {
                Button(L("Copiar la orden")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(button.command, forType: .string)
                }
            }
            let others = model.buttons.groups.filter { $0 != button.group }
            if !others.isEmpty {
                ThemedSubmenu(title: L("Mover a la categoría")) {
                    ForEach(others, id: \.self) { g in Button(g) { model.moveButton(button.id, toGroup: g) } }
                }
            }
        }
    }

    /// Lo que se enseña al pasar el ratón: de una contraseña, sólo su nombre si está en el Llavero (lo demás podría ser
    /// la contraseña escrita a la vista).
    private var helpText: String {
        func named(_ n: String) -> String { model.hasCredential(.named(n)) ? L("contraseña «\(n)»") : "••••" }
        switch button.mode {
        case .clave: return L("escrita en el botón")
        case .pass: return named(button.command)
        case .login:
            guard let p = CommandButton.loginParts(button.command) else { return "••••" }
            return "\(p.user) / \(named(p.credential))"
        default: return button.command
        }
    }
}

/// Rellenar los huecos de un botón ({{interfaz}}, {{peer=192.0.2.1}}): propone lo copiado, lo que ha salido en la
/// pantalla (interfaces e IPs) y lo que usaste otras veces. Esc = no se envía nada.
struct ButtonFillSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var t
    @Stored private var values: [String: String] = [:]

    var body: some View {
        let b = model.pendingButton
        VStack(alignment: .leading, spacing: 14) {
            Text(b?.name ?? "").font(t.ui(15, .bold))
            Text(b.map { $0.filled(ButtonHoles.finalValues($0.holes, values)) } ?? "").font(.system(.callout, design: .monospaced))
                .foregroundStyle(SwiftUI.Color(t.accent2)).textSelection(.enabled)
            ForEach(b?.holes ?? [], id: \.name) { h in
                HStack {
                    Text(h.name).frame(width: 110, alignment: .trailing)
                    TextField(h.value, text: Binding(get: { values[h.name] ?? "" }, set: { values[h.name] = $0 }))
                        .textFieldStyle(.roundedBorder)
                    ThemedMenu {
                        ForEach(suggestions(for: h.name), id: \.self) { v in Button(v) { values[h.name] = v } }
                    } label: { Image(systemName: "list.bullet") }.fixedSize()
                        .disabled(suggestions(for: h.name).isEmpty)
                }
            }
            HStack {
                Spacer()
                Button(L("Cancelar")) { model.pendingButton = nil; dismiss() }.keyboardShortcut(.cancelAction)
                Button(model.multiExecOn ? L("Enviar a todas (MultiExec)") : L("Enviar")) { send() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear {
            values = ButtonHoles.initialValues(b?.holes ?? [], suggestions: suggestions)
        }
    }

    private func send() {
        guard let b = model.pendingButton else { return }
        let filled = ButtonHoles.finalValues(b.holes, values)
        for h in b.holes { ButtonHoles.remember(h.name, filled[h.name] ?? "") }
        model.pendingButton = nil
        dismiss()
        model.automation.run(b, values: filled)
    }

    /// Lo copiado (si encaja), lo de la pantalla y lo usado otras veces, según el nombre del hueco (`ButtonHoles`).
    private func suggestions(for name: String) -> [String] {
        let screen = model.current.map { s in s.lines(from: max(0, s.cursorRow - 300)).joined(separator: "\n") } ?? ""
        return ButtonHoles.suggestions(for: name, clipboard: NSPasteboard.general.string(forType: .string),
                                       screen: screen, remembered: ButtonHoles.remembered(name))
    }
}

/// Editor de botones (Ajustes → Botones): el mismo botones.txt que NetDeck. Lo que se edita y lo que se puede hacer con
/// ello está en `ButtonDraft` (núcleo): aquí sólo se pinta.
struct ButtonEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Stored private var draft = ButtonDraft()
    @Stored private var loaded = false
    @Stored private var newCredential: NewCredential?
    /// Quién pone el aviso de cambios sin guardar en Ajustes (`AppModel.settingsLeave`).
    @Stored private var token = UUID()

    /// Hoja «Nueva contraseña» desde un botón: al guardarla, el botón se queda con su nombre.
    private struct NewCredential: Identifiable {
        let id: CommandButton.ID
        let name: String
        let password: String
    }

    private var host: ButtonDraft.Host {
        .init(load: { model.reloadButtons(); return model.buttons }, store: { model.saveButtons($0) },
              exists: { FileManager.default.fileExists(atPath: ButtonFile.defaultURL.path) },
              group: { model.settings.buttonGroup }, setGroup: { model.settings.buttonGroup = $0 }, ask: .alert)
    }

    var body: some View {
        @Bindable var s = model.settings
        let file = draft.file
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                ThemedSegmented(L("Barra"), selection: $s.buttonBar) { o in
                    o.append(("arriba", L("Arriba")))
                    o.append(("abajo", L("Abajo")))
                    o.append(("oculta", L("Oculta")))
                }
                .frame(width: 240)
                Toggle(L("Por grupos (☰)"), isOn: $s.buttonBarGrouped)
                Spacer()
                Text(AppPaths.tilde(ButtonFile.defaultURL.path))
                    .font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
            }
            .padding(14)
            HStack(spacing: 0) {
                list.frame(width: 270)
                Divider()
                if let i = draft.index { form(i) } else {
                    Text(L("Elige un botón o crea uno")).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            Divider()
            HStack {
                if let p = file.problems.first { Text("⚠︎ \(p)").font(.caption).foregroundStyle(.orange).lineLimit(1) }
                if let r = file.repeatsSummary {
                    Text("⚠︎ \(r)").font(.caption).foregroundStyle(.orange).lineLimit(1).help(r)
                    if file.repeats.contains(where: { $0.kind == .identical }) {
                        Button(L("Quitar los repetidos")) { draft.removeRepeats() }
                            .help(L("Quita los botones iguales a otro de su categoría (mismo nombre, modo y orden). Los que sólo se llaman igual se quedan."))
                    }
                }
                Text(draft.message).font(.caption).lineLimit(1)
                Spacer()
                if file.buttons.isEmpty {
                    Button(L("Empezar con los de ejemplo")) { draft.useSamples() }
                        .help(L("Unos botones de muestra (show interfaces de Cisco, Juniper y Huawei, ping…) para editarlos a tu gusto"))
                }
                Button(L("Importar…")) { importFile() }
                    .help(L("Añade los botones de un botones.txt (p. ej. el de un compañero); no se guardan hasta pulsar «Guardar»"))
                Button(L("Exportar…")) { exportFile() }
                    .help(L("Guarda estos botones en un .txt para pasárselos a otro (las contraseñas no van: sólo su nombre en el Llavero)"))
                    .disabled(file.buttons.isEmpty)
                Button(L("Recargar")) { draft.reload(host) }
                Button(L("Guardar")) { draft.save(host) }
                    .keyboardShortcut("s")
                    .disabled(!draft.dirty)
            }
            .padding(12)
        }
        .onAppear {
            model.settingsLeave = (token, { draft.dirty }, { await draft.leave(host) })
            guard !loaded else { return }
            loaded = true
            draft.load(host, choosing: model.buttonToEdit)
            model.buttonToEdit = nil
        }
        .onDisappear { if model.settingsLeave?.owner == token { model.settingsLeave = nil } }
        .sheet(item: $newCredential) { n in
            CredentialEditorSheet(.init(namedOnly: true, name: n.name, password: n.password, askUser: false)) { ref, result in
                draft.use(ref, in: n.id, result)
            }
        }
    }

    private var list: some View {
        let repeated = draft.file.repeatedIDs
        return VStack(spacing: 0) {
            List(selection: $draft.selected) {
                ForEach(draft.file.groups, id: \.self) { g in
                    Section {
                        ForEach(draft.file.buttons.filter { $0.group == g }) { b in
                            HStack {
                                Text(b.name)
                                if repeated.contains(b.id) {
                                    Image(systemName: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.orange)
                                        .help(L("Repite a otro botón de su categoría"))
                                }
                                Spacer()
                                if let k = b.hotkey { Text(k).font(.caption2.monospaced()).foregroundStyle(.secondary) }
                                Text(b.mode.rawValue).font(.caption2).foregroundStyle(.secondary)
                            }
                            .tag(b.id)
                            .themedContextMenu { buttonMenu(b) }
                        }
                    } header: {
                        HStack {
                            Text(g)
                            Spacer()
                            ThemedMenu { groupMenu(g) } label: { Image(systemName: "ellipsis.circle") }.fixedSize()
                                .help(L("Categoría: renombrar, ordenar, borrar…"))
                        }
                        .themedContextMenu { groupMenu(g) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            HStack(spacing: 4) {
                Button { draft.add(host) } label: { Image(systemName: "plus") }.help(L("Nuevo botón"))
                Group {
                    Button { draft.remove() } label: { Image(systemName: "minus") }.help(L("Borrar"))
                    Button { draft.duplicate() } label: { Image(systemName: "plus.square.on.square") }.help(L("Duplicar"))
                    Button { draft.move(-1) } label: { Image(systemName: "arrow.up") }.help(L("Subir"))
                    Button { draft.move(1) } label: { Image(systemName: "arrow.down") }.help(L("Bajar"))
                }
                .disabled(draft.selected == nil)
                Spacer()
                Button { draft.addGroup(host) } label: { Image(systemName: "folder.badge.plus") }.help(L("Nueva categoría"))
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
    }

    @ViewBuilder private func groupMenu(_ g: String) -> some View {
        let gs = draft.file.groups
        Button(L("Renombrar…")) { draft.renameGroup(g, host) }
        Button(L("Subir la categoría")) { draft.file.moveGroup(g, by: -1) }.disabled(gs.first == g)
        Button(L("Bajar la categoría")) { draft.file.moveGroup(g, by: 1) }.disabled(gs.last == g)
        Button(L("Nuevo botón aquí")) { draft.add(in: g, host) }
        MenuDivider()
        ThemedSubmenu(title: L("Borrar y pasar sus botones a…")) {
            ForEach(gs.filter { $0 != g }, id: \.self) { o in Button(o) { draft.removeGroup(g, movingTo: o, host) } }
        }
        .disabled(gs.count < 2)
        Button(L("Borrar con sus botones…"), role: .destructive) { draft.removeGroup(g, host) }
    }

    @ViewBuilder private func buttonMenu(_ b: CommandButton) -> some View {
        Button(L("Duplicar")) { draft.duplicate(b.id) }
        ThemedSubmenu(title: L("Mover a la categoría")) {
            ForEach(draft.file.groups.filter { $0 != b.group }, id: \.self) { o in
                Button(o) { draft.file.moveButton(b.id, toGroup: o) }
            }
            MenuDivider()
            Button(L("Nueva categoría…")) { draft.addGroup(moving: b.id, host) }
        }
        Button(L("Borrar"), role: .destructive) { draft.remove(b.id) }
    }

    private func form(_ i: Int) -> some View {
        let b = $draft.file.buttons[i], button = draft.file.buttons[i]
        return Form {
            ThemedPicker(L("Categoría"), selection: Binding(get: { button.group }, set: { draft.file.moveButton(button.id, toGroup: $0) }),
                         options: draft.file.groups.map { ($0, $0) })
            LabeledContent(L("Nombre")) { TextField("", text: b.typedName, prompt: Text(L("Nombre"))).frame(maxWidth: 380) }
            ThemedSegmented(L("Modo"), selection: b.formMode, options: CommandButton.modeOptions)
            commandField(b)
            ThemedPicker(L("Tecla rápida"), selection: b.hotkeyText, options: button.hotkeyOptions)
            if let note = draft.hotkeyNote { Text(note).font(.caption).foregroundStyle(.orange) }
            colorRow(b)
            Text(button.help).font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(L("Probar en la pestaña activa")) { model.automation.run(button) }.disabled(model.current == nil)
            }
        }
        .formStyle(.themed)
        .scrollContentBackground(.hidden)
    }

    /// Su color en la barra: el selector, el nombre del que lleva y «Usar el del modo» si tiene uno propio.
    private func colorRow(_ b: Binding<CommandButton>) -> some View {
        LabeledContent(L("Color")) {
            HStack(spacing: 8) {
                ColorPicker(L("Color del botón"), selection: Binding(
                    get: { SwiftUI.Color(b.wrappedValue.tint(in: t)) },
                    set: { new in
                        guard let s = NSColor(new).usingColorSpace(.sRGB) else { return }
                        // (un color de P3 da componentes fuera de 0…1: «#rrggbb» no los cabe)
                        func v(_ x: CGFloat) -> Double { (Double(min(max(x, 0), 1)) * 255).rounded() }
                        b.wrappedValue.color = RGB(v(s.redComponent), v(s.greenComponent), v(s.blueComponent))
                    }), supportsOpacity: false)
                    .labelsHidden()
                    .accessibilityLabel(L("Color del botón"))
                Text(b.wrappedValue.colorNote(in: t)).font(.caption).foregroundStyle(.secondary)
                if b.wrappedValue.color != nil {
                    Button(L("Usar el del modo")) { b.wrappedValue.color = nil }
                }
            }
        }
    }

    /// Lo que hace el botón: texto libre para órdenes y textos; para contraseña, login y sesión se elige de una lista
    /// (las contraseñas con nombre del Llavero, tus sesiones), sin tener que acordarse del nombre exacto.
    @ViewBuilder private func commandField(_ b: Binding<CommandButton>) -> some View {
        let button = b.wrappedValue
        switch button.mode {
        case .pass, .clave:
            ThemedSegmented(L("Origen"), selection: b.origin, options: CommandButton.originOptions)
            if button.mode == .pass {
                credentialPicker(L("Contraseña del Llavero"), b)
            } else {
                LabeledContent(button.prompt) { SecureField("", text: b.written).frame(maxWidth: 380) }
                HStack {
                    Text(L("Queda en botones.txt y en sus copias de seguridad (sólo tu usuario puede leerlas); no va al exportar."))
                        .font(.caption).foregroundStyle(.secondary)
                    Button(L("Guardarla en el Llavero…")) { keep(button) }.disabled(button.command.isEmpty)
                }
            }
        case .login:
            LabeledContent(button.prompt) { TextField("", text: b.loginUser, prompt: Text(button.prompt)).frame(maxWidth: 380) }
            credentialPicker(L("Su contraseña del Llavero"), b)
        case .session:
            ThemedPicker(button.prompt, selection: b.command, options: button.sessionOptions(model.sessions.profiles))
        case .run, .type:
            TextField(button.prompt, text: b.command, axis: .vertical)
                .font(.system(.body, design: .monospaced))
                .lineLimit(2...6)
        }
    }

    /// Las contraseñas con nombre del Llavero (las que usan los botones). Lo que no es una de ellas no se enseña (puede
    /// ser la contraseña escrita a la vista) y se ofrece guardarlo en el Llavero con el nombre del botón.
    @ViewBuilder private func credentialPicker(_ title: String, _ b: Binding<CommandButton>) -> some View {
        let button = b.wrappedValue, names = model.core.credentials.names
        let known = button.credential.isEmpty || model.core.credentials.mayContain(.named(button.credential))
        HStack {
            ThemedPicker(title, selection: b.credential, options: button.credentialOptions(names, known: known))
            Button(L("Nueva…")) { newCredential = NewCredential(id: button.id, name: button.name, password: "") }
                .help(L("Guardar una contraseña nueva en el Llavero y usarla en este botón"))
            Button(L("Gestionar…")) { Task { if await draft.leave(host) { model.openSettings("contraseñas") } } }
                .help(L("Guardar o cambiar contraseñas del Llavero (Ajustes → Contraseñas)"))
        }
        if !known {
            HStack {
                Text(L("Aquí hay un texto que no es una contraseña del Llavero. Si es la contraseña, guárdala en el Llavero: así no queda escrita en botones.txt."))
                    .font(.caption).foregroundStyle(.orange)
                VStack(alignment: .trailing) {
                    Button(L("Guardarla en el Llavero…")) { keep(button) }
                    if button.mode == .pass { Button(L("Dejarla escrita en el botón")) { b.wrappedValue.mode = .clave } }
                }
            }
        } else if names.isEmpty {
            Text(L("No hay contraseñas con nombre en el Llavero: guárdala primero en Ajustes → Contraseñas."))
                .font(.caption).foregroundStyle(.orange)
        }
    }

    /// La que está escrita en el botón, al Llavero con su nombre.
    private func keep(_ b: CommandButton) { newCredential = NewCredential(id: b.id, name: b.name, password: b.credential) }

    private func importFile() {
        let p = NSOpenPanel()
        p.showsHiddenFiles = true                       // (el de NetDeck está en ~/.config/netdeck)
        p.message = L("Elige el botones.txt que quieres importar")
        if p.runModal() == .OK, let u = p.url { draft.importFile(u, host) }
    }

    private func exportFile() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "botones.txt"
        if p.runModal() == .OK, let u = p.url { draft.exportFile(to: u) }
    }
}
