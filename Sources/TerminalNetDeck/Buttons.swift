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
                        Text(L("Sin botones · ✎ para crear")).font(t.ui(10.5)).foregroundStyle(SwiftUI.Color(t.dim))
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
        let c = SwiftUI.Color(color(button.mode))
        Button { model.runButton(button) } label: {
            HStack(spacing: 5) {
                Text(button.name).font(t.ui(11, .semibold)).lineLimit(1)
                if let k = button.hotkey {
                    Text(k).font(t.ui(8.5, .bold)).opacity(0.75)
                        .padding(.horizontal, 3)
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(c.opacity(0.5)))
                }
            }
            .foregroundStyle(hover ? SwiftUI.Color(color(button.mode).readable) : c)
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
            Button(L("Editar…")) { model.openSettings("botones") }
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

    private func color(_ m: CommandButton.Mode) -> RGB {
        switch m {
        case .run: t.accent2
        case .type: t.accent
        case .pass, .clave: t.bad
        case .login: t.special
        case .session: t.good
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

    static let interface = try! NSRegularExpression(pattern: #"(?i)\b(?:(?:xe|ge|et|mge|ae|irb|lo)-\d+(?:/\d+)*(?:\.\d+)?|(?:\d+|x|xx|ten|twenty five|forty|hundred)?g(?:ig(?:abit)?)?e?(?:thernet)?\d+(?:/\d+)+(?:\.\d+)?|(?:gi|te|tw|fo|hu|xg|ge|fa|eth|xge|mge|25ge|100ge|10ge|40ge)\d+(?:/\d+)+(?:\.\d+)?|eth-trunk\d+(?:\.\d+)?|vlanif\d+|bundle-ether\d+(?:\.\d+)?|port-channel\d+|ae\d+(?:\.\d+)?)\b"#)
    static let ip = try! NSRegularExpression(pattern: #"\b(?:\d{1,3}\.){3}\d{1,3}(?:/\d{1,2})?\b"#)

    var body: some View {
        let b = model.pendingButton
        VStack(alignment: .leading, spacing: 14) {
            Text(b?.name ?? "").font(t.ui(15, .bold))
            Text(b.map { $0.filled(values) } ?? "").font(.system(.callout, design: .monospaced))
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
            for h in b?.holes ?? [] { values[h.name] = h.value.isEmpty ? (suggestions(for: h.name).first ?? "") : h.value }
        }
    }

    private func send() {
        guard let b = model.pendingButton else { return }
        var filled = values
        for h in b.holes {
            let v = (values[h.name] ?? "").trimmingCharacters(in: .whitespaces)
            filled[h.name] = v.isEmpty ? h.value : v
            Self.remember(h.name, filled[h.name] ?? "")
        }
        model.pendingButton = nil
        dismiss()
        model.runButton(b, values: filled)
    }

    /// Lo copiado (si encaja), lo de la pantalla y lo usado otras veces, según el nombre del hueco.
    private func suggestions(for name: String) -> [String] {
        let n = name.lowercased()
        let wantsIP = ["ip", "peer", "vecino", "neighbor", "next", "gw", "gateway", "destino", "host", "prefijo", "red"]
            .contains { n.hasPrefix($0) || n.contains("_\($0)") || n.contains("-\($0)") }
        let wantsIf = ["int", "if", "puerto", "port", "eth", "ge", "xe", "trunk"].contains { n.hasPrefix($0) }
        var regs: [NSRegularExpression] = wantsIP ? [Self.ip] : (wantsIf ? [Self.interface] : [Self.interface, Self.ip])
        if !wantsIP, !wantsIf, n.contains("vlan") { regs = [] }
        var out: [String] = []
        if let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !clip.isEmpty, clip.count < 60, !clip.contains("\n"),
           regs.isEmpty || regs.contains(where: { $0.firstMatch(in: clip, range: NSRange(clip.startIndex..., in: clip)) != nil }) {
            out.append(clip)
        }
        if let s = model.current {
            let text = s.lines(from: max(0, s.cursorRow - 300)).joined(separator: "\n")
            for r in regs {
                for m in r.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
                    if let rr = Range(m.range, in: text) { out.append(String(text[rr])) }
                }
            }
        }
        out += UserDefaults.standard.stringArray(forKey: "hueco.\(n)") ?? []
        var seen = Set<String>()
        return out.filter { seen.insert($0).inserted }.prefix(15).map { $0 }
    }

    static func remember(_ name: String, _ v: String) {
        guard !v.isEmpty else { return }
        let k = "hueco.\(name.lowercased())"
        var l = UserDefaults.standard.stringArray(forKey: k) ?? []
        l.removeAll { $0 == v }
        l.insert(v, at: 0)
        UserDefaults.standard.set(Array(l.prefix(10)), forKey: k)
    }
}

/// Editor de botones (Ajustes → Botones): el mismo botones.txt que NetDeck.
struct ButtonEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Stored private var file = ButtonFile()
    @Stored private var selected: UUID?
    @Stored private var message = ""
    @Stored private var loaded = false
    @Stored private var newCredential: NewCredential?

    /// Hoja «Nueva contraseña» desde un botón: al guardarla, el botón se queda con su nombre.
    private struct NewCredential: Identifiable {
        let id = UUID()
        let name: String
        let password: String
        let apply: (String) -> Void
    }

    static let keys = [""] + (1...12).flatMap { n in ["", "S-", "M-", "C-"].map { "\($0)F\(n)" } }

    var body: some View {
        @Bindable var s = model.settings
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
                if let i = file.buttons.firstIndex(where: { $0.id == selected }) { form(i) } else {
                    Text(L("Elige un botón o crea uno")).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            Divider()
            HStack {
                if let p = file.problems.first { Text("⚠︎ \(p)").font(.caption).foregroundStyle(.orange).lineLimit(1) }
                if let r = file.repeatsSummary {
                    Text("⚠︎ \(r)").font(.caption).foregroundStyle(.orange).lineLimit(1).help(r)
                    if file.repeats.contains(where: { $0.kind == .identical }) {
                        Button(L("Quitar los repetidos")) {
                            let n = file.removeIdenticalRepeats()
                            if !file.buttons.contains(where: { $0.id == selected }) { selected = file.buttons.first?.id }
                            message = L("\(n) quitados · pulsa «Guardar»")
                        }
                        .help(L("Quita los botones iguales a otro de su categoría (mismo nombre, modo y orden). Los que sólo se llaman igual se quedan."))
                    }
                }
                Text(message).font(.caption).lineLimit(1)
                Spacer()
                if file.buttons.isEmpty {
                    // (instalación nueva: la barra empieza vacía; éstos no se guardan hasta pulsar «Guardar»)
                    Button(L("Empezar con los de ejemplo")) { file = ButtonFile.samples; selected = file.buttons.first?.id }
                        .help(L("Unos botones de muestra (show interfaces de Cisco, Juniper y Huawei, ping…) para editarlos a tu gusto"))
                }
                Button(L("Importar…")) { importFile() }
                    .help(L("Añade los botones de un botones.txt (p. ej. el de un compañero); no se guardan hasta pulsar «Guardar»"))
                Button(L("Exportar…")) { exportFile() }
                    .help(L("Guarda estos botones en un .txt para pasárselos a otro (las contraseñas no van: sólo su nombre en el Llavero)"))
                    .disabled(file.buttons.isEmpty)
                Button(L("Recargar")) { load() }
                Button(L("Guardar")) {
                    message = model.saveButtons(file).map { "✗ \($0)" } ?? L("✓ Guardados")
                }
                .keyboardShortcut("s")
                .disabled(file.render() == model.buttons.render())
            }
            .padding(12)
        }
        .onAppear { if !loaded { load() } }
        .sheet(item: $newCredential) { n in
            CredentialEditorSheet(ref: nil, namedOnly: true, name: n.name, password: n.password) { ref, result in
                n.apply(ref.account)
                message = result + " · " + L("pulsa «Guardar» para quitarla de botones.txt (sus copias .anterior y .original la conservan)")
            }
        }
    }

    private var list: some View {
        let repetidos = file.repeatedIDs
        return VStack(spacing: 0) {
            List(selection: $selected) {
                ForEach(file.groups, id: \.self) { g in
                    Section {
                        ForEach(file.buttons.filter { $0.group == g }) { b in
                            HStack {
                                Text(b.name)
                                if repetidos.contains(b.id) {
                                    Image(systemName: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.orange)
                                        .help(L("Repite a otro botón de su categoría"))
                                }
                                Spacer()
                                if let k = b.hotkey { Text(k).font(.caption2.monospaced()).foregroundStyle(.secondary) }
                                Text(b.mode.rawValue).font(.caption2).foregroundStyle(.secondary)
                            }
                            .tag(b.id)
                            .themedContextMenu { buttonMenu(b.id) }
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
                Button { add() } label: { Image(systemName: "plus") }.help(L("Nuevo botón"))
                Button { remove() } label: { Image(systemName: "minus") }.disabled(selected == nil).help(L("Borrar"))
                Button { duplicate() } label: { Image(systemName: "plus.square.on.square") }
                    .disabled(selected == nil).help(L("Duplicar"))
                Button { move(-1) } label: { Image(systemName: "arrow.up") }.disabled(selected == nil).help(L("Subir"))
                Button { move(1) } label: { Image(systemName: "arrow.down") }.disabled(selected == nil).help(L("Bajar"))
                Spacer()
                Button { addGroup() } label: { Image(systemName: "folder.badge.plus") }.help(L("Nueva categoría"))
            }
            .buttonStyle(.borderless)
            .padding(8)
        }
    }

    @ViewBuilder private func groupMenu(_ g: String) -> some View {
        let gs = file.groups
        Button(L("Renombrar…")) { renameGroup(g) }
        Button(L("Subir la categoría")) { file.moveGroup(g, by: -1) }.disabled(gs.first == g)
        Button(L("Bajar la categoría")) { file.moveGroup(g, by: 1) }.disabled(gs.last == g)
        Button(L("Nuevo botón aquí")) { add(in: g) }
        MenuDivider()
        ThemedSubmenu(title: L("Borrar y pasar sus botones a…")) {
            ForEach(gs.filter { $0 != g }, id: \.self) { o in Button(o) { file.removeGroup(g, movingTo: o) } }
        }
        .disabled(gs.count < 2)
        Button(L("Borrar con sus botones…"), role: .destructive) { removeGroup(g) }
    }

    @ViewBuilder private func buttonMenu(_ id: CommandButton.ID) -> some View {
        let g = file.buttons.first { $0.id == id }?.group
        Button(L("Duplicar")) { selected = file.duplicateButton(id, suffix: L(" (copia)")) ?? selected }
        ThemedSubmenu(title: L("Mover a la categoría")) {
            ForEach(file.groups.filter { $0 != g }, id: \.self) { o in Button(o) { file.moveButton(id, toGroup: o) } }
            MenuDivider()
            Button(L("Nueva categoría…")) {
                Task {
                    if let n = await SessionEditor.ask(L("Nombre de la categoría nueva")), ButtonFile.validGroup(n) {
                        file.moveButton(id, toGroup: n)
                    }
                }
            }
        }
        Button(L("Borrar"), role: .destructive) { selected = id; remove() }
    }

    private func form(_ i: Int) -> some View {
        let b = $file.buttons[i]
        return Form {
            ThemedPicker(L("Categoría"), selection: Binding(get: { file.buttons[i].group },
                                                     set: { file.moveButton(file.buttons[i].id, toGroup: $0) })) { o in
                for x in file.groups { o.append((x, x)) }
            }
            LabeledContent(L("Nombre")) { TextField("", text: b.name, prompt: Text(L("Nombre"))).frame(maxWidth: 380) }
            // (las dos de contraseña son un solo modo: el origen se elige abajo; lo escrito en el botón no pasa a la vista)
            ThemedSegmented(L("Modo"), selection: Binding(get: { file.buttons[i].mode == .clave ? .pass : file.buttons[i].mode },
                                                       set: { m in
                                                           guard !(m == .pass && file.buttons[i].mode.isPassword) else { return }
                                                           if file.buttons[i].mode == .clave { file.buttons[i].command = "" }
                                                           file.buttons[i].mode = m
                                                       })) { o in
                for x in CommandButton.Mode.allCases where x != .clave { o.append((x, x.title)) }
            }
            commandField(i)
            ThemedPicker(L("Tecla rápida"), selection: Binding(get: { file.buttons[i].hotkey ?? "" },
                                                       set: { file.buttons[i].hotkey = $0.isEmpty ? nil : $0 })) { o in
                for k in Self.keys { o.append((k, k.isEmpty ? L("(ninguna)") : keyName(k))) }
            }
            if let k = file.buttons[i].hotkey, file.buttons.filter({ $0.hotkey == k }).count > 1 {
                Text(L("La tecla \(k) la usa otro botón")).font(.caption).foregroundStyle(.orange)
            }
            Text(help(file.buttons[i].mode)).font(.caption).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(L("Probar en la pestaña activa")) { model.runButton(file.buttons[i]) }.disabled(model.current == nil)
            }
        }
        .formStyle(.themed)
        .scrollContentBackground(.hidden)
    }

    /// Lo que hace el botón: texto libre para órdenes y textos; para contraseña, login y sesión se elige de una lista
    /// (las contraseñas con nombre del Llavero, tus sesiones), sin tener que acordarse del nombre exacto.
    @ViewBuilder private func commandField(_ i: Int) -> some View {
        let b = $file.buttons[i]
        switch file.buttons[i].mode {
        case .pass, .clave:
            let id = file.buttons[i].id
            ThemedSegmented(L("Origen"), selection: Binding(get: { file.buttons[i].mode }, set: { m in
                guard m != file.buttons[i].mode else { return }
                file.buttons[i].command = ""
                file.buttons[i].mode = m
            })) { o in
                o.append((CommandButton.Mode.pass, L("Del Llavero")))
                o.append((CommandButton.Mode.clave, L("Escrita en el botón")))
            }
            if file.buttons[i].mode == .pass {
                credentialPicker(L("Contraseña del Llavero"), selection: b.command, button: file.buttons[i].name) {
                    setMode(id, .clave, command: nil)
                }
            } else {
                // (una línea: un salto de línea pegado rompería botones.txt; «\r\n» es un solo carácter, de ahí `isNewline`)
                LabeledContent(L("Contraseña")) {
                    SecureField("", text: Binding(get: { file.buttons[i].command },
                                                  set: { file.buttons[i].command = $0.filter { !$0.isNewline } }))
                        .frame(maxWidth: 380)
                }
                HStack {
                    Text(L("Queda en botones.txt y en sus copias de seguridad (sólo tu usuario puede leerlas); no va al exportar."))
                        .font(.caption).foregroundStyle(.secondary)
                    Button(L("Guardarla en el Llavero…")) {
                        newCredential = NewCredential(name: file.buttons[i].name, password: file.buttons[i].command) {
                            setMode(id, .pass, command: $0)
                        }
                    }
                    .disabled(file.buttons[i].command.isEmpty)
                }
            }
        case .login:
            let parts = CommandButton.loginParts(file.buttons[i].command)
            let user = parts?.user ?? file.buttons[i].command.trimmingCharacters(in: .whitespaces), cred = parts?.credential ?? ""
            LabeledContent(L("Usuario")) { TextField("", text: Binding(get: { user }, set: { file.buttons[i].command = "\($0.trimmingCharacters(in: .whitespaces)) / \(cred)" }), prompt: Text(L("Usuario"))).frame(maxWidth: 380) }
            credentialPicker(L("Su contraseña del Llavero"), selection: Binding(get: { cred }, set: { file.buttons[i].command = "\(user) / \($0)" }),
                             button: file.buttons[i].name)
        case .session:
            let names = model.sessions.profiles.map(\.name)
            ThemedPicker(L("Sesión"), selection: b.command) { o in
                o.append(("", L("(elige una)")))
                for x in model.sessions.profiles { o.append((x.name, x.displayName)) }
                if !b.command.wrappedValue.isEmpty, !names.contains(b.command.wrappedValue) { o.append((b.command.wrappedValue, L("\(b.command.wrappedValue) (no está en tus sesiones)"))) }
            }
        case .run, .type:
            TextField(prompt(file.buttons[i].mode), text: b.command, axis: .vertical)
                .font(.system(.body, design: .monospaced))
                .lineLimit(2...6)
        }
    }

    /// Las contraseñas con nombre del Llavero (las que usan los botones). Lo que no es una de ellas no se enseña (puede
    /// ser la contraseña escrita a la vista) y se ofrece guardarlo en el Llavero con el nombre del botón.
    @ViewBuilder private func credentialPicker(_ title: String, selection: Binding<String>, button: String,
                                               keepInButton: (() -> Void)? = nil) -> some View {
        let named = model.keychainAccounts.filter { $0.service == .named }.map(\.account)
        let unknown = !selection.wrappedValue.isEmpty && !named.contains(selection.wrappedValue) && !model.core.keychainLoading && model.core.keychainError == nil
        HStack {
            ThemedPicker(title, selection: selection) { o in
                o.append(("", L("(elige una)")))
                for x in named { o.append((x, x)) }
                if unknown { o.append((selection.wrappedValue, L("•••• (no está en el Llavero)"))) }
            }
            Button(L("Nueva…")) {
                newCredential = NewCredential(name: button, password: "") { selection.wrappedValue = $0 }
            }
            .help(L("Guardar una contraseña nueva en el Llavero y usarla en este botón"))
            Button(L("Gestionar…")) { model.openSettings("contraseñas") }
                .help(L("Guardar o cambiar contraseñas del Llavero (Ajustes → Contraseñas)"))
        }
        if unknown {
            HStack {
                Text(L("Aquí hay un texto que no es una contraseña del Llavero. Si es la contraseña, guárdala en el Llavero: así no queda escrita en botones.txt."))
                    .font(.caption).foregroundStyle(.orange)
                VStack(alignment: .trailing) {
                    Button(L("Guardarla en el Llavero…")) {
                        newCredential = NewCredential(name: button, password: selection.wrappedValue) { selection.wrappedValue = $0 }
                    }
                    if let keepInButton { Button(L("Dejarla escrita en el botón")) { keepInButton() } }
                }
            }
        } else if named.isEmpty {
            Text(L("No hay contraseñas con nombre en el Llavero: guárdala primero en Ajustes → Contraseñas."))
                .font(.caption).foregroundStyle(.orange)
        }
    }

    private func prompt(_ m: CommandButton.Mode) -> String {
        switch m {
        case .run: L("Orden (varias con « ;; »)")
        case .type: L("Texto a escribir")
        case .pass: L("Nombre de la contraseña del Llavero")
        case .clave: L("Contraseña")
        case .login: L("usuario / nombre-de-la-contraseña")
        case .session: L("Sesión del ssh_config")
        }
    }

    private func help(_ m: CommandButton.Mode) -> String {
        switch m {
        case .run: L("Escribe la orden y pulsa Intro. Varias: una a una esperando al equipo (se para si da error). Huecos: {{interfaz}}, {{vlan=100}}.")
        case .type: L("Sólo la escribe, para que la completes tú. También admite huecos {{…}}.")
        case .pass: L("Escribe esa contraseña del Llavero + Intro, sólo si la línea pide «Password:» (si no, no hace nada).")
        case .clave: L("Escribe la contraseña de este botón + Intro, sólo si la línea pide «Password:» (si no, no hace nada).")
        case .login: L("Escribe el usuario cuando pidan «Username:/login:» y luego su contraseña cuando la pidan.")
        case .session: L("Abre una pestaña con esa sesión.")
        }
    }

    private func keyName(_ k: String) -> String {
        k.replacingOccurrences(of: "S-", with: "⇧").replacingOccurrences(of: "M-", with: "⌥").replacingOccurrences(of: "C-", with: "⌃")
    }

    private func load() {
        file = model.buttons
        loaded = true
        selected = selected ?? file.buttons.first?.id
        message = FileManager.default.fileExists(atPath: ButtonFile.defaultURL.path) ? "" : L("Botones de ejemplo: «Guardar» para crear el archivo")
    }

    /// Un botones.txt de otro: se añaden a los tuyos (sin repetir) o los sustituyen. Queda en el editor hasta «Guardar».
    private func importFile() {
        let p = NSOpenPanel()
        p.showsHiddenFiles = true                       // (el de NetDeck está en ~/.config/netdeck)
        p.message = L("Elige el botones.txt que quieres importar")
        guard p.runModal() == .OK, let u = p.url else { return }
        let size = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= 1_000_000 else { message = L("✗ \(u.lastPathComponent) es demasiado grande para ser un botones.txt"); return }
        let other: ButtonFile
        do { other = try ButtonFile(contentsOf: u) } catch {
            ErrorLog.error("botones", "importar \(u.lastPathComponent): \(error.localizedDescription)")
            message = L("✗ No se ha podido leer \(u.lastPathComponent) (¿es un texto UTF-8?)")
            return
        }
        guard !other.buttons.isEmpty else {
            message = L("✗ \(u.lastPathComponent) no tiene botones (formato «Grupo :: modo :: Nombre :: comando»)")
            return
        }
        let skipped = other.problems.isEmpty ? "" : L(" · \(String(other.problems.count)) líneas mal escritas se han saltado")
        Task {
            var replace = false
            if !file.buttons.isEmpty {
                let r = await ThemedAlert.run(L("Importar \(String(other.buttons.count)) botones de \(u.lastPathComponent)"),
                                              message: L("«Añadir» los junta con los tuyos (los repetidos no se duplican); «Sustituir» deja sólo los importados."),
                                              buttons: [L("Añadir"), L("Sustituir"), L("Cancelar")], destructive: 1)
                guard r.button == 0 || r.button == 1 else { return }
                replace = r.button == 1
            }
            if replace || file.buttons.isEmpty {
                file.buttons = other.buttons
                message = L("✓ \(String(other.buttons.count)) botones importados: «Guardar» para quedártelos") + skipped
            } else {
                let r = file.merge(other)
                message = L("✓ \(String(r.added)) añadidos, \(String(r.repeated)) ya los tenías: «Guardar» para quedártelos") + skipped
            }
            selected = file.buttons.first?.id
            DebugLog.log("botones", "importados de \(u.lastPathComponent) (\(replace ? "sustituir" : "añadir"))")
        }
    }

    /// Lo que hay en el editor a un .txt con el mismo formato (para pasárselo a otro).
    private func exportFile() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "botones.txt"
        guard p.runModal() == .OK, let u = p.url else { return }
        do {
            try file.withoutSecrets.save(to: u)         // (SafeFile: copia .anterior si ya había uno y sólo para ti)
            message = L("✓ \(String(file.buttons.count)) botones exportados a \(u.lastPathComponent)")
        } catch {
            ErrorLog.error("botones", "exportar \(u.lastPathComponent): \(error.localizedDescription)")
            message = "✗ \(error.localizedDescription)"
        }
    }

    /// Cambia el origen de la contraseña de un botón (por su id: la hoja puede cerrarse con otro elegido).
    private func setMode(_ id: UUID, _ mode: CommandButton.Mode, command: String?) {
        guard let i = file.buttons.firstIndex(where: { $0.id == id }) else { return }
        file.buttons[i].mode = mode
        if let command { file.buttons[i].command = command }
    }

    private func add(in group: String? = nil) {
        let g = group ?? file.buttons.first { $0.id == selected }?.group ?? model.settings.buttonGroup
        let b = CommandButton(group: g.isEmpty ? "General" : g, mode: .run, name: L("Nuevo"), command: "")
        let at = (file.buttons.lastIndex { $0.group == b.group }).map { $0 + 1 } ?? file.buttons.count
        file.buttons.insert(b, at: at)
        selected = b.id
    }

    private func duplicate() {
        guard let id = selected else { return }
        selected = file.duplicateButton(id, suffix: L(" (copia)")) ?? selected
    }

    private func remove() {
        guard let i = file.buttons.firstIndex(where: { $0.id == selected }) else { return }
        file.buttons.remove(at: i)
        selected = file.buttons.indices.contains(i) ? file.buttons[i].id : file.buttons.last?.id
    }

    private func move(_ d: Int) {
        guard let id = selected else { return }
        file.moveButton(id, by: d)
    }

    // MARK: categorías (el grupo de cada botón; el orden, el del archivo)

    private func addGroup() {
        Task {
            guard let n = await SessionEditor.ask(L("Nombre de la categoría nueva"))?.trimmingCharacters(in: .whitespaces), !n.isEmpty else { return }
            if file.groups.contains(n) { message = L("Ya hay una categoría «\(n)»"); return }
            guard let id = file.addGroup(n, buttonName: L("Nuevo")) else { message = L("Nombre no válido (sin «::» ni «#» delante)"); return }
            selected = id
        }
    }

    private func renameGroup(_ g: String) {
        Task {
            guard let n = await SessionEditor.ask(L("Renombrar la categoría «\(g)»"), value: g)?.trimmingCharacters(in: .whitespaces), !n.isEmpty, n != g else { return }
            guard ButtonFile.validGroup(n) else { message = L("Nombre no válido (sin «::» ni «#» delante)"); return }
            if file.groups.contains(n), !(await confirm(L("Ya hay una categoría «\(n)»: ¿juntarlas?"), L("Juntar"))) { return }
            file.renameGroup(g, to: n)
            if model.settings.buttonGroup == g { model.settings.buttonGroup = n }
        }
    }

    private func removeGroup(_ g: String) {
        let n = file.buttons.filter { $0.group == g }.count
        Task {
            guard await confirm(L("¿Borrar la categoría «\(g)» y sus \(n) botones?"), L("Borrar")) else { return }
            file.removeGroup(g)
            if !file.buttons.contains(where: { $0.id == selected }) { selected = file.buttons.first?.id }
        }
    }

    private func confirm(_ title: String, _ ok: String) async -> Bool {
        await ThemedAlert.confirm(title, message: L("No se guarda hasta que pulses «Guardar» (queda copia en botones.txt.anterior)."), ok: ok)
    }
}
