import AppKit
import NetDeckCore
import SwiftUI

/// Gestor de Sesiones (como el Session Manager de SecureCRT): crear, editar, duplicar, borrar,
/// grupos y su contraseña, importar. Guarda en ~/.config/netdeck/ssh_config. Como hoja (⇧⌘E) o dentro de Ajustes
/// (`embedded`: ocupa la sección, sin «Cerrar»; los cambios sin guardar se preguntan al salir de ella).
struct SessionEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Environment(\.dismiss) private var dismiss
    var embedded = false
    /// Quién pone el aviso de cambios sin guardar en Ajustes (`AppModel.settingsLeave`).
    @Stored private var token = UUID()
    /// Lo que se está editando y lo que se puede hacer con ello (núcleo): aquí sólo se pinta.
    @Stored private var draft = SessionDraft()
    @Stored private var query = ""
    @Stored private var changing: CredentialRef?
    @Stored private var creatingCredential = false
    @Stored private var moreOptions = false
    /// Puertos /dev/cu.* de este Mac (se buscan al abrir y con ↻).
    @Stored private var ports: [String] = []
    /// Fuentes monoespaciadas instaladas (para el perfil; se buscan al abrir).
    @Stored private var families: [String] = []
    /// Ya cargado (onAppear puede repetirse: no se vuelve a leer el archivo ni a crear otra sesión nueva).
    @Stored private var loaded = false
    /// Hay una acción en curso: los clics seguidos no la repiten.
    @Stored private var busy = false

    private var file: SessionFile {
        get { draft.file }
        nonmutating set { draft.file = newValue }
    }
    private var message: String {
        get { draft.message }
        nonmutating set { draft.message = newValue }
    }
    private var saving: Bool { draft.gate.saving }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                list.frame(width: 300)
                NeonLine(vertical: true, color: t.panel)
                Group {
                    if draft.importing {
                        ImportPane(draft: draft)
                    } else if let i = index {
                        form(i)
                    } else {
                        placeholder
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            NeonLine(color: t.panel)
            footer
        }
        .frame(width: embedded ? nil : 940, height: embedded ? nil : 640)
        .frame(maxWidth: embedded ? .infinity : nil, maxHeight: embedded ? .infinity : nil)
        .background(SwiftUI.Color(t.background))
        .onAppear {
            if embedded { model.settingsLeave = (token, { dirty || draft.gate.blocks(.close) != nil }, { await confirmLeave() }) }
            guard !loaded else { return }
            loaded = true
            draft.load(model.sessionFile, focus: model.editorFocus)
            model.editorFocus = nil
            ports = SerialLine.devices()
            families = Fonts.monospacedFamilies()
        }
        .onDisappear {
            if model.settingsLeave?.owner == token { model.settingsLeave = nil }
        }
        .sheet(isPresented: Binding(get: { changing != nil }, set: { if !$0 { changing = nil } })) {
            if let ref = changing { PasswordChangeSheet(ref: ref) { message = $0 } }
        }
        .sheet(isPresented: $creatingCredential) {
            CredentialEditorSheet(.init(namedOnly: true, usualUser: index.map { file.sessions[$0].user } ?? "")) { ref, result in
                draft.use(ref.account, users: model.settings.credentialUsers)
                message = result
            }
        }
    }

    private var index: Int? { draft.index }
    private var dirty: Bool { draft.dirty }

    // MARK: lista

    private var list: some View {
        VStack(spacing: 0) {
            HStack {
                Text(L("SESIONES")).font(t.ui(13, .heavy)).tracking(3).foregroundStyle(SwiftUI.Color(t.accent))
                Text("\(file.sessions.count)").font(t.ui(10)).foregroundStyle(SwiftUI.Color(t.dim))
                Spacer()
                if dirty { Text(L("● sin guardar")).font(t.ui(10, .bold)).foregroundStyle(SwiftUI.Color(t.warning)) }
            }
            .padding(.horizontal, 12).padding(.top, 14)
            SearchField(text: $query, prompt: L("Filtrar")).padding(10)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(file.groups, id: \.self) { g in
                        let items = draft.matching(query, in: g)
                        if !items.isEmpty {
                            groupHeader(g)
                            ForEach(items) { row($0) }
                        }
                    }
                }
                .padding(.horizontal, 8)
            }
            NeonLine(color: t.panel)
            HStack(spacing: 6) {
                IconButton(icon: "plus",
                           help: L("Nueva sesión")) { once { draft.add(to: draft.session?.group) } }.disabled(busy)
                IconButton(icon: "plus.square.on.square",
                           help: L("Duplicar")) { once(draft.duplicate) }.disabled(busy || index == nil)
                IconButton(icon: "trash", help: L("Borrar")) { once(delete) }.disabled(busy || index == nil)
                IconButton(icon: "chevron.up", help: L("Subir (dentro de su grupo)")) { draft.move(-1) }.disabled(index == nil)
                IconButton(icon: "chevron.down", help: L("Bajar (dentro de su grupo)")) { draft.move(1) }.disabled(index == nil)
                Spacer()
                ThemedMenu {
                    Button(L("Todas (JSON)…")) { export(groups: nil, csv: false) }
                    Button(L("Todas (CSV)…")) { export(groups: nil, csv: true) }
                    if !file.groups.isEmpty {
                        MenuDivider()
                        ForEach(file.groups, id: \.self) { g in Button(L("Grupo «\(g)» (JSON)…")) { export(groups: [g], csv: false) } }
                    }
                } label: { Image(systemName: "square.and.arrow.up") }.fixedSize()
                    .help(L("Exportar (sin contraseñas)"))
                // (en la columna estrecha, sin texto: cabe entero)
                IconButton(icon: "square.and.arrow.down", tint: t.accent2,
                           help: L("SecureCRT, MobaXterm, PuTTY, electerm, CSV, un ssh_config o un JSON exportado")) { draft.importing = true }
            }
            .padding(8)
        }
        .background(SwiftUI.Color(t.bar))
    }

    private func groupHeader(_ g: String) -> some View {
        HStack(spacing: 6) {
            Text(g.uppercased()).font(t.ui(10, .bold)).tracking(2).foregroundStyle(SwiftUI.Color(t.accent2))
            if let c = file.groupCredentials[g], !c.isEmpty {
                Image(systemName: "key.fill").font(.system(size: 8)).foregroundStyle(SwiftUI.Color(t.warning)).help(L("Contraseña del grupo: \(c)"))
            }
            Rectangle().fill(SwiftUI.Color(t.accent2).opacity(0.25)).frame(height: 1)
            ThemedMenu {
                Button(L("Nueva sesión en «\(g)»")) { draft.add(to: g) }
                Button(L("Renombrar grupo…")) { renameGroup(g) }
                Button(L("Exportar el grupo (JSON)…")) { export(groups: [g], csv: false) }
                Button(L("Exportar el grupo (CSV)…")) { export(groups: [g], csv: true) }
                ThemedSubmenu(title: L("Contraseña del grupo")) {
                    Button(L("(ninguna)")) { file.setGroupCredential(nil, for: g) }
                    ForEach(SessionDraft.namedAccounts(model.keychainAccounts), id: \.self) { n in Button(n) { file.setGroupCredential(n, for: g) } }
                }
                MenuDivider()
                Button(L("Quitar el grupo (sus sesiones pasan a General)")) { file.removeGroup(g) }
            } label: { Image(systemName: "ellipsis.circle").foregroundStyle(SwiftUI.Color(t.dim)) }.fixedSize()
        }
        .padding(.horizontal, 6).padding(.top, 12).padding(.bottom, 4)
    }

    private func row(_ s: EditableSession) -> some View {
        let on = s.id == draft.selected
        return HStack(spacing: 8) {
            Image(systemName: s.kind.icon(jump: !s.jump.isEmpty))
                .font(.system(size: 10)).foregroundStyle(SwiftUI.Color(on ? t.onTab : t.accent2)).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(s.displayName).font(t.ui(12, .semibold)).lineLimit(1)
                Text(s.endpoint(here: L("Este Mac"))).font(t.ui(9.5)).opacity(0.7).lineLimit(1)
            }
            Spacer(minLength: 0)
            if model.settings.startupSession == s.name {
                Image(systemName: "power").font(.system(size: 9)).foregroundStyle(SwiftUI.Color(on ? t.onTab : t.warning))
                    .help(L("Se abre al arrancar (⌥⌘K)"))
            }
            if model.favorites.contains(s.name) {
                Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(SwiftUI.Color(on ? t.onTab : t.warning))
            }
        }
        .foregroundStyle(SwiftUI.Color(on ? t.onTab : t.text))
        .padding(.vertical, 5).padding(.horizontal, 7)
        .background(RoundedRectangle(cornerRadius: 6).fill(on ? SwiftUI.Color(t.tab) : SwiftUI.Color.clear))
        .contentShape(Rectangle())
        .onTapGesture { draft.choose(s.id) }
        .draggable(s.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first.flatMap(UUID.init(uuidString:)), id != s.id else { return false }
            draft.drop(id, onto: s.id)
            return true
        }
        .themedContextMenu {
            Button(L("Subir")) { draft.selected = s.id; draft.move(-1) }
            Button(L("Bajar")) { draft.selected = s.id; draft.move(1) }
            MenuDivider()
            Button(L("Duplicar")) { draft.selected = s.id; draft.duplicate() }
            Button(L("Borrar")) { draft.selected = s.id; delete() }
        }
    }

    private var placeholder: some View {
        VStack(spacing: 14) {
            Image(systemName: "server.rack").font(.system(size: 34)).foregroundStyle(SwiftUI.Color(t.accent2))
            Text(L("Elige una sesión o crea una nueva")).font(t.ui(13)).foregroundStyle(SwiftUI.Color(t.dim))
            HStack {
                NeonButton(title: L("Nueva sesión"), icon: "plus") { once { draft.add(to: nil) } }.disabled(busy)
                NeonButton(title: L("Importar"), icon: "square.and.arrow.down", tint: t.accent2) { draft.importing = true }
            }
        }
    }

    // MARK: formulario

    private func form(_ i: Int) -> some View {
        let s = $draft.file.sessions[i]
        let advanced = file.sessions[i].hasAdvanced
        return Form {
            Section {
                Text(L("Una sesión es un equipo guardado: con un clic entras en él.")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    LabeledContent(L("Grupo")) { TextField("", text: s.group, prompt: Text(L("Grupo"))).frame(maxWidth: 380) }
                    ThemedMenu {
                        ForEach(file.groups, id: \.self) { g in Button(g) { file.sessions[i].group = g } }
                    } label: { Image(systemName: "chevron.down.circle") }.fixedSize()
                }
                LabeledContent(L("Nombre")) {
                    TextField("", text: Binding(get: { file.sessions[i].displayName }, set: { draft.rename($0) }),
                              prompt: Text(L("core-01 o Core 01 Madrid"))).frame(maxWidth: 380)
                }
                if let n = file.sessions[i].nameNote {
                    Text(n.text).font(.caption).foregroundStyle(n.isProblem ? AnyShapeStyle(SwiftUI.Color(t.bad)) : AnyShapeStyle(.secondary))
                }
                LabeledContent(L("Descripción")) { TextField("", text: s.summary, prompt: Text(L("opcional"))).frame(maxWidth: 380) }
                Toggle(L("⏻ Abrir al arrancar (sólo una; ⌥⌘K la abre cuando quieras)"), isOn: Binding(
                    get: { model.settings.startupSession == file.sessions[i].name },
                    set: { model.settings.startupSession = $0 ? file.sessions[i].name : "" }))
            } header: { header(L("SESIÓN")) }

            Section {
                let k = file.sessions[i].kind
                ThemedPicker(L("Tipo"), selection: Binding(get: { file.sessions[i].kind },
                                                      set: { file.sessions[i].setKind($0) })) { o in
                    for x in SessionProfile.Transport.allCases { o.append((x, x.label)) }
                }
                if k.isNetwork {
                    LabeledContent(L("IP o nombre del equipo")) { TextField("", text: s.host, prompt: Text("192.0.2.10")).frame(maxWidth: 380) }
                    LabeledContent(L("Tu usuario en ese equipo (vacío: \(AppPaths.userName))")) { TextField("", text: s.user, prompt: Text(AppPaths.userName)).frame(maxWidth: 380) }
                    LabeledContent(L("Puerto (vacío: el normal)")) { TextField("", text: s.port, prompt: Text(EditableSession.defaultPort(k))).frame(maxWidth: 380) }
                }
                if k.isNetwork, k != .ftp {
                    ThemedPicker(L("¿Hay que pasar por otro equipo para llegar?"), selection: s.jump, options: draft.jumps(of: file.sessions[i]))
                }
                if k.isNetwork, k != .ftp {
                    Text(L("Elige el equipo intermedio (bastión). Tiene que estar guardado como sesión. La app pasa por él sola."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                if k == .ssh || k == .sftp {
                    HStack {
                        LabeledContent(L("Clave SSH (sólo si te han dado un archivo de clave)")) { TextField("", text: s.keyFile, prompt: Text(L("(ninguna)"))).frame(maxWidth: 380) }
                        Button(L("Elegir…")) { chooseKey(i) }
                    }
                    Toggle(L("Equipo antiguo: márcalo si al conectar sale un error de «no matching…»"), isOn: s.legacy)
                }
                switch k {
                case .sftp: note(L("Se abre en el explorador gráfico (con el mismo alias, salto, puerto y usuario que ssh); la consola sftp, con un clic. La contraseña, como en ssh."))
                case .ftp: note(L("Se abre en el explorador gráfico de la app (subir, bajar, renombrar, borrar). FTP no va cifrado: si el equipo lo admite, mejor SFTP. La contraseña, del Llavero o se pide."))
                case .local: note(L("Tu shell de inicio en este Mac (como ⌘T): sin contraseñas ni MultiExec."))
                case .serial: serialFields(i)
                case .ssh, .telnet: EmptyView()
                }
            } header: { header(L("CONEXIÓN")) }

            if [.ssh, .telnet, .sftp].contains(file.sessions[i].kind) { passwordSection(i) }

            if !advanced, file.sessions[i].kind != .ftp {
                Section {
                    Button(moreOptions ? L("Ocultar las opciones de más") : L("Más opciones (no hace falta tocarlas)")) { moreOptions.toggle() }
                }
            }

            if advanced || moreOptions, [.ssh, .sftp].contains(file.sessions[i].kind) {
                Section {
                    TextEditor(text: s.extraText).themedEditor()
                        .font(.system(.callout, design: .monospaced))
                        .frame(minHeight: 60)
                } header: { header(L("OPCIONES DE SSH (AVANZADO)")) } footer: {
                    Text(L("Una por línea: LocalForward 8080 192.0.2.1:80 · ServerAliveInterval 30 · …")).font(.caption)
                }
            }

            if advanced || moreOptions, file.sessions[i].kind != .sftp, file.sessions[i].kind != .ftp { profileSection(i) }

            Section {
                TextEditor(text: s.notesText).themedEditor()
                    .font(.system(.callout, design: .monospaced))
                    .frame(minHeight: 44)
            } header: { header(L("NOTAS")) } footer: {
                Text(L("Una por línea; se guardan como comentarios «# …» de la sesión (p. ej. «@proyecto despliegue»).")).font(.caption)
            }
        }
        .formStyle(.themed)
        .scrollContentBackground(.hidden)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }

    /// Puerto serie: los /dev/cu.* que hay ahora (o la ruta a mano), velocidad y trama.
    @ViewBuilder private func serialFields(_ i: Int) -> some View {
        let line = $draft.file.sessions[i].serial
        let cur = file.sessions[i].serial.device
        HStack {
            ThemedPicker(L("Puerto serie"), selection: line.device) { o in
                o.append(("", L("(elige uno)")))
                if !cur.isEmpty, !ports.contains(cur) { o.append((cur, L("\(cur) (no conectado)"))) }
                for x in ports { o.append((x, x)) }
            }
            IconButton(icon: "arrow.clockwise", help: L("Volver a buscar puertos")) { ports = SerialLine.devices() }
        }
        LabeledContent(L("Ruta del puerto")) { TextField("", text: line.device, prompt: Text("/dev/cu.usbserial-0001")).frame(maxWidth: 380) }
        if !cur.isEmpty, !SerialLine.isValidDevice(cur) {
            Text(L("Sólo /dev/cu.* o /dev/tty.*, sin espacios ni símbolos")).font(.caption).foregroundStyle(SwiftUI.Color(t.bad))
        }
        ThemedPicker(L("Velocidad"), selection: line.speed) { o in
            for x in SerialLine.speeds { o.append((x, "\(x)")) }
        }
        ThemedSegmented(L("Bits de datos"), selection: line.dataBits) { o in
            for x in [8, 7, 6, 5] { o.append((x, "\(x)")) }
        }
        ThemedSegmented(L("Paridad"), selection: line.parity) { o in
            o.append((SerialLine.Parity.none, L("Ninguna")))
            o.append((SerialLine.Parity.even, L("Par")))
            o.append((SerialLine.Parity.odd, L("Impar")))
        }
        ThemedSegmented(L("Bits de parada"), selection: line.stopBits) { o in
            o.append((1, "1"))
            o.append((2, "2"))
        }
        note(L("La app abre el puerto y le aplica velocidad, bits de datos, paridad y bits de parada (sin control de flujo); si el puerto no acepta algún valor, la pestaña lo dice y no se conecta. Para salir, cierra la pestaña."))
    }

    /// Perfil de la pestaña (`TerminalProfile`): cada campo, de serie, «Heredar» lo de Ajustes (y sigue sus cambios).
    private func profileSection(_ i: Int) -> some View {
        let p = $draft.file.sessions[i].terminal
        let cur = file.sessions[i].terminal, th = model.themes.current, set = model.settings
        let base = TerminalProfile.Inherited(
            theme: th.name, font: set.fontFamily.isEmpty ? (Fonts.firstInstalled(th.fonts) ?? L("monoespaciada del sistema")) : set.fontFamily,
            size: TerminalFont.size(set.fontSize, themeSize: (model.themes.theme(id: cur.theme) ?? th).size),
            lineSpacing: set.lineSpacing, scrollback: set.scrollback)
        let problem = cur.prompt.isEmpty ? nil : PromptRule.problem(cur.prompt)
        return Section {
            ThemedPicker(L("Tema"), selection: p.theme, options: cur.themeOptions(base, all: model.themes.all.map(\.theme)))
            ThemedPicker(L("Fuente"), selection: p.fontFamily, options: cur.fontOptions(base, installed: families))
            ThemedPicker(L("Tamaño"), selection: p.fontSize, options: cur.sizeOptions(base))
            ThemedPicker(L("Interlineado"), selection: p.lineSpacing, options: cur.spacingOptions(base))
            ThemedPicker(L("Líneas guardadas"), selection: p.savedLines, options: cur.scrollbackOptions(base))
            ThemedPicker(L("Tecla ⌥"), selection: p.optionAsMeta, options: TerminalProfile.metaOptions)
            ThemedPicker(L("Retroceso"), selection: p.backspaceSendsCtrlH, options: TerminalProfile.backspaceOptions)
            LabeledContent(L("Prompt (regex)")) {
                TextField("", text: p.prompt, prompt: Text(L("Heredar (genérico)"))).frame(maxWidth: 380)
                    .font(.system(.callout, design: .monospaced))
            }
            if let problem {
                Text(L("Prompt no válido: \(problem)")).font(.caption).foregroundStyle(SwiftUI.Color(t.bad))
            }
        } header: { header(L("PERFIL")) } footer: {
            Text(L("Lo que dejes en «Heredar» sigue a Ajustes. El prompt (p. ej. ^core-\\d+[#>]$) sustituye al genérico para saber que has entrado y para el pegado seguro; una línea que pide contraseña, passphrase u OTP nunca cuenta como prompt.")).font(.caption)
        }
    }

    private func passwordSection(_ i: Int) -> some View {
        let password = draft.password(of: file.sessions[i], known: model.keychainAccounts, byDefault: model.settings.defaultCredential)
        return Section {
            HStack {
                ThemedPicker(L("Entra con"), selection: Binding(get: { file.sessions[i].credential },
                                                                set: { draft.use($0, users: model.settings.credentialUsers) }),
                             options: password.own)
                Button(L("Nueva…")) { creatingCredential = true }
                    .help(L("Guardar una contraseña nueva en el Llavero y usarla en esta sesión"))
            }
            ThemedPicker(L("Para todo el grupo «\(file.sessions[i].group)»"), selection: Binding(
                get: { file.groupCredentials[file.sessions[i].group] ?? "" },
                set: { file.groupCredentials[file.sessions[i].group] = $0.isEmpty ? nil : $0 }), options: password.group)
            HStack {
                Text(password.inUse).font(.caption).foregroundStyle(.secondary)
                if password.missing { Text(L("(no está en el Llavero)")).font(.caption).foregroundStyle(.orange) }
                Spacer()
                if let ref = password.assigned {
                    Button(password.missing ? L("Guardarla…") : L("Cambiar contraseña…")) { changing = ref }
                }
            }
        } header: { header(L("CONTRASEÑA DE ESTE EQUIPO")) } footer: {
            Text(L("Sólo se escribe cuando la pide el usuario de este equipo.")).font(.caption)
        }
    }

    private func header(_ s: String) -> some View {
        Text(s).font(t.ui(10, .bold)).tracking(2).foregroundStyle(SwiftUI.Color(t.accent2))
    }

    // MARK: pie

    private var footer: some View {
        HStack(spacing: 10) {
            let problems = file.problems()
            if let p = problems.first {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(SwiftUI.Color(t.bad))
                Text(p).font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.bad)).lineLimit(2)
            } else {
                Text(message.isEmpty ? AppPaths.tilde(SessionFile.defaultURL.path) : message)
                    .font(t.ui(11)).foregroundStyle(SwiftUI.Color(message.hasPrefix("✗") ? t.bad : t.dim)).lineLimit(2)
            }
            Spacer()
            if !embedded {
                Button(L("Cerrar")) { DispatchQueue.main.async { close() } }.keyboardShortcut(.cancelAction)
            }
            NeonButton(title: L("Conectar"), icon: "bolt.horizontal", tint: t.accent2) { once { draft.connect(host) } }
                .disabled(busy || saving || index.map { !EditableSession.isValidName(file.sessions[$0].name) } ?? true)
                .help(L("Abre la sesión tal como está, sin guardar los cambios"))
            // (⌘S: en la hoja, guardar y conectar; en Ajustes, sólo guardar: se sigue editando)
            NeonButton(title: L("Guardar"), icon: "checkmark", active: dirty) { once { Task { await draft.save(connect: false, host) } } }
                .disabled(busy || saving || !problems.isEmpty || !dirty)
                .help(L("Guarda los cambios sin abrir ninguna pestaña"))
                .keyboardShortcut(embedded ? KeyboardShortcut("s") : nil)
            NeonButton(title: L("Guardar y conectar"), icon: "bolt.horizontal.fill", tint: t.good) { once { Task { await draft.save(connect: true, host) } } }
                .disabled(busy || saving || !problems.isEmpty || index == nil)
                .keyboardShortcut(embedded ? nil : KeyboardShortcut("s"))
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(SwiftUI.Color(t.bar))
    }

    // MARK: acciones

    private func export(groups: Set<String>?, csv: Bool) {
        draft.export(groups: groups, csv: csv) { name in
            let p = NSSavePanel()
            p.nameFieldStringValue = name
            return p.runModal() == .OK ? p.url : nil
        }
    }

    private func delete() {
        guard let i = index else { return }
        let id = file.sessions[i].id, name = file.sessions[i].displayName
        Task {
            guard await ThemedAlert.confirm(L("¿Borrar la sesión «\(name)»?"), message: L("Se quita al pulsar «Guardar» (queda una copia en ssh_config.anterior). Su contraseña del Llavero no se toca."), ok: L("Borrar"), destructive: true) else { return }
            draft.remove(id)
        }
    }

    private func renameGroup(_ g: String) {
        Task {
            guard let n = await Self.ask(L("Renombrar el grupo «\(g)»"), value: g), !n.isEmpty, n != g else { return }
            file.renameGroup(g, to: n)
        }
    }

    private func chooseKey(_ i: Int) {
        let p = NSOpenPanel()
        p.showsHiddenFiles = true
        p.directoryURL = AppPaths.home.appendingPathComponent(".ssh")
        guard p.runModal() == .OK, let u = p.url else { return }
        file.sessions[i].keyFile = AppPaths.tilde(u.path)
    }

    /// Tras abrir la pestaña: la hoja se cierra; dentro de Ajustes, se cierran los Ajustes para verla.
    private var host: SessionDraft.Host {
        .init(store: { await model.saveSessions($0) }, sessions: { model.sessions }, open: { model.open($0) },
              openUnsaved: { model.open($0) }, finish: { if embedded { model.showSettings = false } else { dismiss() } })
    }

    /// Una acción a la vez y fuera del gesto: los clics seguidos (crear, borrar, guardar, conectar…) no la repiten, y
    /// si abre un aviso modal (borrar, cerrar con cambios) lo hace con el clic ya terminado, sin congelar la hoja.
    private func once(_ action: @escaping @MainActor () -> Void) {
        guard !busy else { return }
        busy = true
        DispatchQueue.main.async {
            action()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { busy = false }
        }
    }

    private func close() {
        Task { if await confirmLeave() { dismiss() } }
    }

    /// Antes de cerrar la hoja o de salir de la sección de Ajustes: con cambios, guardar, descartar o quedarse.
    private func confirmLeave() async -> Bool {
        await draft.leave(host) {
            await ThemedAlert.run(L("Hay cambios sin guardar"), buttons: [L("Guardar"), L("Descartar"), L("Cancelar")]).button
        }
    }

    static func ask(_ title: String, value: String = "") async -> String? {
        let r = await ThemedAlert.run(title, buttons: [L("Aceptar"), L("Cancelar")], field: ("", value, false))
        return r.button == 0 ? r.text.trimmingCharacters(in: .whitespaces) : nil
    }
}

/// Importar: lo que hay en este Mac (SecureCRT, exports) o un archivo/carpeta; marcas cuáles y se añaden al gestor.
struct ImportPane: View {
    @Environment(\.theme) private var t
    let draft: SessionDraft
    @Stored private var result: SessionImporter.Result?
    @Stored private var chosen: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L("IMPORTAR SESIONES")).font(t.ui(16, .heavy)).tracking(3).foregroundStyle(SwiftUI.Color(t.accent))
            Text(L("SecureCRT (la carpeta Sessions o un .ini), MobaXterm (.mxtsessions), PuTTY (.reg), electerm (.json), ")
                 + L("CSV del inventario, un ssh_config o un JSON exportado desde aquí. Las carpetas pasan a ser grupos. Nunca se importa ninguna contraseña."))
                .font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim))
            HStack(spacing: 8) {
                ForEach(SessionImporter.suggestions(), id: \.1) { name, url in
                    NeonButton(title: name, icon: "sparkles", tint: t.accent2) { read(url) }
                }
                NeonButton(title: L("Elegir archivo o carpeta…"), icon: "folder") { pick() }
            }
            if let r = result {
                HStack {
                    Text(L("\(r.format): \(r.sessions.count) nuevas")).font(t.ui(12, .bold))
                    if !r.skipped.isEmpty { Text(L("· \(r.skipped.count) saltadas")).font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim)) }
                    Spacer()
                    Button(chosen.count == r.sessions.count ? L("Ninguna") : L("Todas")) {
                        chosen = chosen.count == r.sessions.count ? [] : Set(r.sessions.map(\.id))
                    }
                }
                List {
                    ForEach(r.sessions) { s in
                        Toggle(isOn: Binding(get: { chosen.contains(s.id) },
                                             set: { if $0 { chosen.insert(s.id) } else { chosen.remove(s.id) } })) {
                            HStack {
                                Text(s.name).font(t.ui(12, .semibold))
                                Text(s.importedEndpoint)
                                    .font(t.ui(10.5)).foregroundStyle(SwiftUI.Color(t.dim))
                                Spacer()
                                Text(L(nombre: s.group)).font(t.ui(10, .bold)).foregroundStyle(SwiftUI.Color(t.accent2))
                            }
                        }
                    }
                    if !r.skipped.isEmpty {
                        Section(L("Saltadas")) {
                            ForEach(Array(r.skipped.enumerated()), id: \.offset) { _, x in
                                Text("\(x.0): \(x.1)").font(t.ui(10.5)).foregroundStyle(SwiftUI.Color(t.dim))
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                HStack {
                    Spacer()
                    NeonButton(title: L("Añadir \(chosen.count) al gestor"), icon: "plus", active: !chosen.isEmpty) {
                        draft.take(r.sessions.filter { chosen.contains($0.id) })
                    }
                    .disabled(chosen.isEmpty)
                }
            } else {
                Spacer()
            }
        }
        .padding(20)
    }

    private func pick() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.showsHiddenFiles = true
        guard p.runModal() == .OK, let u = p.url else { return }
        read(u)
    }

    private func read(_ u: URL) {
        let r = draft.read(u)
        result = r
        chosen = Set(r.sessions.map(\.id))
    }
}

extension SessionProfile.Transport {
    /// Icono de la lista: el de su tipo (ssh con salto, con la flecha).
    func icon(jump: Bool) -> String {
        switch self {
        case .ssh: jump ? "arrow.triangle.turn.up.right.diamond.fill" : "terminal.fill"
        case .telnet: "cable.connector"
        case .sftp: "folder.fill"
        case .ftp: "externaldrive.connected.to.line.below"
        case .serial: "cable.connector.horizontal"
        case .local: "apple.terminal"
        }
    }
}
