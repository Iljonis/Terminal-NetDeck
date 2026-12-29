import AppKit
import NetDeckCore
import SwiftUI
import UniformTypeIdentifiers

/// Ajustes (⌘,): dentro de la ventana, con el tema (en pantalla completa no se van a otro escritorio).
struct SettingsOverlay: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    /// Preguntando si se guardan los cambios de la sección: los clics seguidos no lo repiten.
    @Stored private var leaving = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    /// Ya a la vista: el panel entra de 0,98 a su tamaño mientras el velo funde (el velo no se escala, que dejaría
    /// ver los bordes).
    @Stored private var shown = false

    static var sections: [(id: String, title: String, icon: String)] { [
        ("contraseñas", L("Contraseñas"), "key.fill"), ("sesiones", L("Sesiones"), "server.rack"),
        ("listas", L("Listas"), "list.bullet.rectangle"), ("temas", L("Temas"), "paintpalette.fill"),
        ("fuentes", L("Fuentes"), "textformat"), ("resaltado", L("Resaltado"), "highlighter"),
        ("botones", L("Botones"), "rectangle.grid.1x2.fill"), ("registro", L("Registro"), "record.circle"),
        ("terminal", L("Terminal"), "terminal.fill"), ("general", L("General"), "gearshape.fill"),
    ] }

    var body: some View {
        ZStack {
            SwiftUI.Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { leave(to: nil) }
            HStack(spacing: 0) {
                nav
                NeonLine(vertical: true, color: t.panel)
                content
                    .font(t.ui(13))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .scrollContentBackground(.hidden)
            }
            .frame(maxWidth: 1000, maxHeight: 720)
            .background(SwiftUI.Color(t.background.opaque))
            .clipShape(RoundedRectangle(cornerRadius: t.neon ? 6 : 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: t.neon ? 6 : 14, style: .continuous)
                .strokeBorder(SwiftUI.Color(t.accent).opacity(t.neon ? 0.6 : 0.25)))
            .shadow(color: SwiftUI.Color(t.accent).opacity(0.3), radius: t.glow(20))
            .shadow(color: .black.opacity(0.4), radius: 30)
            .scaleEffect(shown || reduce ? 1 : 0.98)
            .padding(30)
        }
        .tint(SwiftUI.Color(t.accent))
        .foregroundStyle(SwiftUI.Color(t.text))
        .onExitCommand { leave(to: nil) }
        .onAppear { withAnimation(Motion.enter) { shown = true } }
        // (funde al entrar y al salir: la transición y la animación las pone `ContentView`, con «Reducir movimiento»)
    }

    private var nav: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(t.neon ? L("AJUSTES") : L("Ajustes")).font(t.ui(t.neon ? 15 : 18, .heavy)).tracking(t.neon ? 3 : 0)
                .foregroundStyle(SwiftUI.Color(t.neon ? t.accent : t.text))
                .padding(.horizontal, 10).padding(.top, 18).padding(.bottom, 14)
            ForEach(Self.sections, id: \.id) { sec in
                let on = model.settingsTab == sec.id
                Button { leave(to: sec.id) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: sec.icon).frame(width: 18)
                            .foregroundStyle(SwiftUI.Color(on ? t.onTab : t.accent2))
                        Text(sec.title).font(t.ui(12.5, on ? .bold : .regular))
                        Spacer()
                    }
                    .foregroundStyle(SwiftUI.Color(on ? t.onTab : t.text))
                    .padding(.vertical, 7).padding(.horizontal, 10)
                    .background(RoundedRectangle(cornerRadius: t.neon ? 4 : 8).fill(on ? SwiftUI.Color(t.tab) : SwiftUI.Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            NeonButton(title: L("Cerrar"), icon: "xmark") { leave(to: nil) }
                .keyboardShortcut(.cancelAction)
                .padding(10)
        }
        .padding(.horizontal, 8)
        .frame(width: 200)
        .background(SwiftUI.Color(t.bar.opaque))
    }

    @ViewBuilder private var content: some View {
        switch model.settingsTab {
        case "sesiones": SessionEditor(embedded: true)
        case "listas": ListSheet(embedded: true)
        case "temas": ThemeSettings()
        case "fuentes": FontSettings()
        case "resaltado": HighlightSettings()
        case "botones": ButtonSettings()
        case "registro": LogSettings()
        case "terminal": TerminalSettings()
        case "general": GeneralSettings()
        default: PasswordSettings()
        }
    }

    /// Otra sección (`tab`) o cerrar (`nil`); si la de ahora tiene cambios sin guardar, antes se pregunta.
    private func leave(to tab: String?) {
        guard tab != model.settingsTab, !leaving else { return }
        leaving = true
        Task {
            defer { leaving = false }
            if let g = model.settingsLeave, !(await g.check()) { return }
            if let tab { model.settingsTab = tab } else { model.showSettings = false }
        }
    }
}

// MARK: - contraseñas

/// Cambiar una contraseña del Llavero (la sustituye: `save` actualiza si ya existe). Dos veces, para no equivocarse.
/// Nunca se guarda ni se registra en otro sitio.
struct PasswordChangeSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let ref: CredentialRef
    /// Si también es la de otras sesiones (`SessionDraft.sharing`).
    var warning: String?
    var done: (String) -> Void = { _ in }
    @Stored private var first = ""
    @Stored private var second = ""
    @Stored private var error = ""

    var body: some View {
        let exists = model.hasCredential(ref)
        Form {
            Section {
                if let warning { Text(warning).font(.caption).foregroundStyle(.orange) }
                SecureField(L("Contraseña nueva"), text: $first)
                SecureField(L("Escríbela otra vez"), text: $second)
                if !second.isEmpty, first != second {
                    Text(L("No coinciden")).font(.caption).foregroundStyle(.orange)
                }
                if !error.isEmpty { Text(error).font(.caption).foregroundStyle(.red) }
            } header: {
                Text(exists ? L("Cambiar «\(ref.account)»") : L("Guardar «\(ref.account)»"))
            } footer: {
                Text(L("Se guarda sólo en el Llavero y se olvida su bloqueo por fallo."))
                    .font(.caption)
            }
        }
        .formStyle(.themed)
        .frame(width: 420)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(L("Cancelar")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(exists ? L("Sustituir") : L("Guardar")) { save() }
                    .disabled(first.isEmpty || first != second)
            }
        }
    }

    private func save() {
        let pw = first
        first = ""; second = ""                     // (vacías: el botón se apaga mientras se guarda)
        Task {
            do {
                done(try await model.core.credentials.replace(ref, with: pw))
                dismiss()
            } catch { self.error = error.localizedDescription }
        }
    }
}

// MARK: - temas

struct ThemeSettings: View {
    @Environment(\.theme) private var t
    @Environment(AppModel.self) private var model
    @Stored private var hovered: String?
    @Stored private var message = ""
    /// «Personalizar colores» desplegado (`ThemeColorsEditor`).
    @Stored private var colorsOpen = false

    var body: some View {
        @Bindable var s = model.settings
        let themes = model.themes
        VStack(alignment: .leading, spacing: 0) {
            ThemePreview(theme: hovered.flatMap(themes.theme(id:)) ?? themes.current)
                .frame(height: 190)
                .padding([.horizontal, .top], 14)
            HStack(spacing: 10) {
                Toggle(L("Seguir al Mac (claro / oscuro)"), isOn: $s.themeAuto)
                if s.themeAuto {
                    ThemedPicker(L("Claro"), selection: $s.themeLight, options: options).frame(maxWidth: 220)
                    ThemedPicker(L("Oscuro"), selection: $s.themeDark, options: options).frame(maxWidth: 220)
                }
                Spacer()
                Button(L("Personalizar colores…")) { colorsOpen = true }
                Button(L("Importar tema…"), action: importFile)
                    .help(L("Un .tema de NetDeck o un .json de NyaTerm"))
            }
            .font(t.ui(12))
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            if !message.isEmpty { Text(message).font(t.ui(11)).padding(.horizontal, 14) }
            ScrollViewReader { proxy in
                // (el editor arriba, bajo su botón: debajo de la galería había que saltar al final antes de que la
                // cuadrícula perezosa midiera sus tarjetas, y se pintaba encima de ellas)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ThemeColorsEditor(expanded: $colorsOpen)
                            .padding([.horizontal, .top], 14)
                            .id("colores")
                        ThemeGallery(active: themes.current.id,
                                     select: { id in
                                         if s.themeAuto { s.themeAuto = false }
                                         model.selectTheme(id)
                                     },
                                     hover: { hovered = $0 },
                                     remove: { model.removeTheme($0) })
                            .padding(14)
                    }
                }
                .onChange(of: colorsOpen) { if colorsOpen { withAnimation(Motion.move(.default, reduce: Motion.reduced)) { proxy.scrollTo("colores", anchor: .top) } } }
                // (captura «settings:temas:colores»: el editor ya desplegado)
                .onAppear {
                    if ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT_ACTION"] == "settings:temas:colores" { colorsOpen = true }
                }
            }
        }
        .background(SwiftUI.Color(themes.current.background))
        .foregroundStyle(SwiftUI.Color(themes.current.text))
        .environment(\.theme, themes.current)
        .onChange(of: s.themeAuto) { model.followAppearance() }
        .onChange(of: s.themeLight) { model.followAppearance() }
        .onChange(of: s.themeDark) { model.followAppearance() }
    }

    private var options: [(value: String, label: String)] {
        model.themes.all.map { ($0.theme.id, $0.theme.name) }
    }

    private func importFile() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [UTType(filenameExtension: "tema") ?? .plainText, .json]
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return }
        message = p.urls.map { model.themes.importTheme(file: $0) }.joined(separator: " · ")
    }
}

// MARK: - fuentes (aparte de los temas: se cambian cuando quieras)

struct FontSettings: View {
    @Environment(\.theme) private var t
    @Environment(AppModel.self) private var model
    @Stored private var families: [String] = []
    @Stored private var message = ""
    @Stored private var installing: String?
    @Stored private var sliding = false       // (mientras se arrastra un deslizador, se aplica al soltar)

    var body: some View {
        @Bindable var s = model.settings
        let th = model.themes.current
        let size = TerminalFont.size(s.fontSize, themeSize: th.size)          // (el de verdad, también en «Automático»)
        Form {
            Section(L("Terminal")) {
                ThemedPicker(L("Fuente"), selection: $s.fontFamily,
                             options: th.terminalFontOptions(s.fontFamily, families: families, isInstalled: Fonts.isInstalled))
                if let missing = th.missingTerminalFont(s.fontFamily, isInstalled: Fonts.isInstalled) {
                    HStack {
                        Label(missing.note, systemImage: "exclamationmark.triangle").font(t.ui(11.5))
                        Spacer()
                        if installing == missing.family { ProgressView().controlSize(.small) }
                        else { Button(L("Instalar")) { install(missing.family) }.disabled(installing != nil) }
                    }
                }
                HStack {
                    Text(L("Tamaño"))
                    Slider(value: Binding(get: { size }, set: { s.fontSize = TerminalFont.setting($0) }), in: TerminalFont.sizes, step: 1,
                           onEditingChanged: slid)
                        .accessibilityLabel(L("Tamaño"))
                    Text(L("\(Int(size)) pt")).monospacedDigit().frame(width: 50, alignment: .trailing)
                }
                Toggle(L("Automático: el del tema (\(Int(TerminalFont.size(0, themeSize: th.size))) pt)"),
                       isOn: Binding(get: { s.fontSize == 0 }, set: { s.fontSize = $0 ? 0 : size }))
                HStack {
                    Text(L("Interlineado"))
                    Slider(value: Binding(get: { s.lineSpacing }, set: { s.lineSpacing = TerminalFont.lineSpacing($0) }),
                           in: TerminalFont.lineSpacings, step: 0.05, onEditingChanged: slid)
                        .accessibilityLabel(L("Interlineado"))
                    Text(s.lineSpacing.formatted(.number.precision(.fractionLength(2)))).monospacedDigit()
                        .frame(width: 50, alignment: .trailing)
                }
                Toggle(L("Trazo fino (sin suavizado de la letra; se nota en pantallas Retina)"),
                       isOn: Binding(get: { !s.fontSmoothing }, set: { s.fontSmoothing = !$0 }))
                Text(L("core-01(config)# interface xe-0/0/1\nadmin@core-01> show bgp summary | match Estab"))
                    .font(SwiftUI.Font(model.terminalFont))
                    .foregroundStyle(SwiftUI.Color(th.text))
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(SwiftUI.Color(th.background))
            }
            Section(L("Interfaz")) {
                ThemedPicker(L("Fuente"), selection: $s.uiFontFamily,
                             options: th.interfaceFontOptions(s.uiFontFamily, families: families, isInstalled: Fonts.isInstalled))
            }
            Section {
                ForEach(catalog, id: \.self) { f in
                    let ok = Fonts.isInstalled(f)
                    HStack {
                        Text(f).font(ok ? .custom(f, size: 13) : .body)
                        if f == th.fonts.first { Text(L("oficial de \(th.name)")).font(t.ui(11)).foregroundStyle(.secondary) }
                        Spacer()
                        if ok {
                            Button(L("Terminal")) { s.fontFamily = f }.disabled(s.fontFamily == f)
                            Button(L("Interfaz")) { s.uiFontFamily = f }.disabled(s.uiFontFamily == f)
                        } else if installing == f {
                            ProgressView().controlSize(.small)
                        } else {
                            Button(L("Instalar")) { install(f) }.disabled(installing != nil)
                        }
                    }
                }
                if !message.isEmpty { Text(message).font(t.ui(11)) }
            } header: { Text(L("Fuentes de los temas")) } footer: {
                Text(L("Se instalan mediante Homebrew (brew install --cask font-…).")).font(t.ui(11))
            }
        }
        .formStyle(.themed)
        .onAppear { families = Fonts.monospacedFamilies() }
        .onChange(of: s.fontFamily) { model.applyAppearance() }
        .onChange(of: s.fontSize) { if !sliding { model.applyAppearance() } }
        .onChange(of: s.lineSpacing) { if !sliding { model.applyAppearance() } }
        .onChange(of: s.fontSmoothing) { model.applyAppearance() }
    }

    /// Tamaño e interlineado: cada paso rehace la letra de todas las pestañas (y su tamaño en el equipo), así que se
    /// aplica una vez, al soltar.
    private func slid(_ editing: Bool) {
        sliding = editing
        if !editing { model.applyAppearance() }
    }

    /// Todas las fuentes que recomiendan los temas (instalados y del catálogo).
    private var catalog: [String] { Theme.fontCatalog(model.themes.all.map(\.theme)) }

    private func install(_ f: String) {
        installing = f
        message = L("Instalando «\(f)»…")
        Task {
            let ok = await Fonts.install(f)
            installing = nil
            message = ok ? L("«\(f)» instalada ✓") : L("No se ha podido instalar «\(f)» (¿falta Homebrew?)")
            families = Fonts.monospacedFamilies()
            model.applyAppearance()
        }
    }
}

// MARK: - resaltado (tipo ChromaTerm)

struct HighlightSettings: View {
    @Environment(\.theme) private var t
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var s = model.settings
        let cfg = model.highlightConfig
        Form {
            Section {
                Toggle(L("Resaltar la salida de los equipos"), isOn: $s.highlightEnabled)
                ThemedPicker(L("Reglas"), selection: $s.highlightSource) { o in
                    for x in AppSettings.HighlightSource.allCases { o.append((x, x.label)) }
                }
                // (qué hace la opción elegida; la misma explicación que en Windows)
                Text(s.highlightSource.explanation).font(.caption).foregroundStyle(.secondary)
                Toggle(L("Con los colores del tema"), isOn: $s.highlightThemeColors)
                HStack {
                    Text(model.highlightFile.map { AppPaths.tilde($0.path) } ?? "—")
                        .font(t.ui(11)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.head)
                    Spacer()
                    Button(L("Abrir en el editor…")) {
                        if let u = model.customizeHighlight() { NSWorkspace.shared.open(u) }
                    }
                    .help(L("Crea una copia personalizada (si no la hay) y la abre en tu editor de texto"))
                    Button(L("Recargar")) { model.reloadHighlight() }
                }
                if !cfg.problems.isEmpty {
                    Text(L("No se han podido leer: ") + cfg.problems.joined(separator: " · ")).font(t.ui(11)).foregroundStyle(.red)
                }
            } header: { Text(L("Resaltado tipo ChromaTerm")) } footer: {
                Text(L("Mismo formato que ChromaTerm (description, regex, color «f.cyan bold», exclusive). ")
                     + L("No toca los colores que ya pone el equipo ni las pantallas completas (vi, less, top)."))
                    .font(t.ui(11))
            }
            Section(L("Vista previa")) {
                HighlightPreview(enabled: s.highlightEnabled).environment(\.theme, model.themes.current)
            }
            HighlightColorsSection()
            HighlightRuleList()
        }
        .formStyle(.themed)
        .onChange(of: s.highlightEnabled) { model.applyHighlight() }
        .onChange(of: s.highlightThemeColors) { model.applyHighlight() }
        .onChange(of: s.highlightSource) { model.reloadHighlight() }
    }

}

/// Ajustes → Resaltado: qué tono es cada color con nombre del resaltado («green», «red»…) con el tema actual. Las
/// reglas siguen diciendo el nombre del hueco («f.cyan»); aquí se ve su muestra y el nombre del color que lleva de
/// verdad, que con cada tema puede ser otro (como los huecos ANSI de iTerm2: nombre fijo y su muestra al lado).
struct HighlightColorsSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t

    var body: some View {
        let th = model.themes.current
        let mine = model.settings.highlightColors[th.id] ?? [:]
        let swatches = HighlightSwatch.all(model.highlightPalette(for: th), on: th, custom: mine,
                                           rules: model.highlightConfig.enabledRules(disabled: model.settings.highlightDisabled))
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 8) {
                ForEach(swatches) { s in
                    let (n, c, uses) = (s.name, s.color, s.uses)
                    HStack(alignment: .top, spacing: 6) {
                        ColorPicker(n, selection: Binding(
                            get: { SwiftUI.Color(c) },
                            set: { c in
                                guard let s = NSColor(c).usingColorSpace(.sRGB) else { return }
                                // (un color fuera de sRGB, de P3, da componentes fuera de 0…1: «#rrggbb» no los cabe)
                                func v(_ x: CGFloat) -> Double { Double(min(max(x, 0), 1) * 255) }
                                model.setHighlightColor(n, RGB(v(s.redComponent), v(s.greenComponent), v(s.blueComponent)))
                            }), supportsOpacity: false)
                            .labelsHidden()
                            .help(L("Elegir el color de «f.\(n)»"))
                            .accessibilityLabel(L("«f.\(n)»: \(c.nombre)"))
                            .accessibilityHint(uses)
                        // (el nombre del color que lleva, en ese color y sobre el fondo del terminal: así se ve si se
                        //  lee; debajo, el hueco con el que lo piden las reglas)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.nombre).font(.callout.monospaced().bold())
                                .foregroundStyle(SwiftUI.Color(s.readable ? c : th.text))
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(RoundedRectangle(cornerRadius: 4).fill(SwiftUI.Color(th.background)))
                                .overlay {
                                    if !s.readable { RoundedRectangle(cornerRadius: 4).strokeBorder(SwiftUI.Color(th.dim)) }
                                }
                            Text(verbatim: "f.\(n)").font(.caption.monospaced()).foregroundStyle(.secondary)
                                .padding(.leading, 6)
                            Text(uses.isEmpty ? L("Ninguna regla lo usa") : uses).font(.caption).foregroundStyle(.secondary)
                                .lineLimit(2).padding(.leading, 6)
                                .help(uses)
                        }
                        .accessibilityHidden(true)
                        if s.custom {
                            Button { model.setHighlightColor(n, nil) } label: { Image(systemName: "arrow.uturn.backward") }
                                .buttonStyle(.borderless).help(L("Volver al color del tema"))
                                .accessibilityLabel(L("Volver al color del tema"))
                        }
                    }
                }
            }
        } header: {
            HStack {
                Text(L("Colores del resaltado (tema «\(th.name)»)"))
                Spacer()
                Button(L("Volver a los del tema")) {
                    model.settings.highlightColors[th.id] = nil
                    model.applyHighlight()
                }
                .disabled(mine.isEmpty)
            }
        } footer: {
            Text(L("Sólo cambian el texto que colorea el resaltado en el terminal, y sólo con este tema: la interfaz y los demás temas siguen igual. Las reglas piden el hueco («f.green»): aquí eliges su color, el nombre de al lado dice el que se ve y debajo sale qué reglas lo usan."))
                .font(t.ui(11))
        }
    }
}

// MARK: - registro de las sesiones

struct LogSettings: View {
    @Environment(\.theme) private var t
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var s = model.settings
        Form {
            Section {
                Toggle(L("Grabar todas las sesiones a un archivo"), isOn: $s.logEnabled)
                HStack {
                    Text(AppPaths.tilde(s.logPath))
                        .font(.callout.monospaced()).lineLimit(1).truncationMode(.head)
                    Spacer()
                    Button(L("Elegir carpeta…")) {
                        let p = NSOpenPanel()
                        p.canChooseDirectories = true
                        p.canChooseFiles = false
                        p.canCreateDirectories = true
                        p.directoryURL = s.logURL
                        if p.runModal() == .OK, let u = p.url { s.logPath = u.path }
                    }
                    Button(L("Abrir")) {
                        AppPaths.ensure(s.logURL)
                        NSWorkspace.shared.open(s.logURL)
                    }
                }
                Button(L("Volver a la predeterminada (~/Documents/netdeck-logs)")) { s.logPath = SessionLogger.defaultDirectory.path }
                    .disabled(s.logPath == SessionLogger.defaultDirectory.path)
            } header: { Text(L("Registro de las sesiones")) } footer: {
                Text(L("Texto limpio: sin colores y con los paginadores borrados, en CARPETA/AAAA-MM-DD/sesión_HH-MM-SS.log. ")
                     + L("Mientras graba sale ● REC en la esquina; clic derecho en una pestaña para grabar o parar sólo esa."))
                    .font(t.ui(11))
            }
            Section(L("Ahora")) {
                let rec = model.tabs.filter { $0.logFile != nil }
                if rec.isEmpty { Text(L("Ninguna pestaña grabando")).foregroundStyle(.secondary) }
                ForEach(rec) { t in
                    HStack {
                        Text("● \(t.title)").foregroundStyle(.red)
                        Spacer()
                        Button(L("Abrir")) { t.logFile.map { _ = NSWorkspace.shared.open($0) } }
                        Button(L("Parar")) { model.toggleLog(t) }
                    }
                }
            }
            Section {
                Toggle(L("Registro de depuración"), isOn: $s.debugLog)
                HStack {
                    Text(AppPaths.tilde(DebugLog.file.path)).font(.caption.monospaced())
                    Spacer()
                    Button(L("Abrir")) { DebugLog.flush(); NSWorkspace.shared.open(DebugLog.file) }
                }
            } header: { Text(L("Depuración")) } footer: {
                Text(L("Qué hace la app (pestañas, saltos, MultiExec, decisiones de contraseña…), nunca contraseñas.")).font(t.ui(11))
            }
        }
        .formStyle(.themed)
    }
}

// MARK: - general

struct GeneralSettings: View {
    @Environment(\.theme) private var t
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var s = model.settings
        Form {
            Section {
                ForEach(ToolbarLayout.catalog) { b in
                    Toggle(b.title, isOn: Binding(get: { s.toolbar.isVisible(b) }, set: { s.toolbar.setVisible(b, $0) }))
                }
            } header: { Text(L("Barra superior")) } footer: {
                Text(L("El botón «+», Ajustes y los controles de acciones activas siempre permanecen visibles.")).font(t.ui(11))
            }
            Section(L("Idioma")) {
                ThemedSegmented(L("Idioma de la interfaz"), selection: $s.language) { o in
                    for x in Idioma.allCases { o.append((x, x.nombre)) }
                }
            }
            Section(L("Sesiones")) {
                HStack {
                    LabeledContent("ssh_config") { TextField("", text: $s.sshConfigPath, prompt: Text("ssh_config")).frame(maxWidth: 380) }
                    Button(L("Elegir…")) {
                        let p = NSOpenPanel()
                        p.showsHiddenFiles = true
                        p.directoryURL = s.sshConfigURL.deletingLastPathComponent()
                        if p.runModal() == .OK, let u = p.url { s.sshConfigPath = u.path }
                    }
                    Button(L("Mostrar en Finder")) { model.revealSessionsFile() }
                    Button(L("Recargar")) { model.reloadSessions() }
                }
                Text(L("\(model.sessions.profiles.count) sesiones · anotaciones: # @grupo, # @clave, # @clave-grupo, # @desc, # @telnet"))
                    .font(t.ui(11)).foregroundStyle(.secondary)
            }
            Section(L("Al arrancar")) {
                ThemedPicker(L("Sesión de inicio"), selection: $s.startupSession) { o in
                    o.append(("", L("(ninguna)")))
                    if !s.startupSession.isEmpty, model.startupProfile == nil { o.append((s.startupSession, L("\(s.startupSession) (ya no existe)"))) }
                    for x in model.sessions.profiles { o.append((x.name, x.displayName)) }
                }
                Toggle(L("Abrir una terminal local al arrancar si no hay otras pestañas"), isOn: $s.startupLocalTerminal)
                Text(L("La sesión de inicio también se marca con clic derecho en la lista y se abre con ⌥⌘K; la terminal local, con ⌘T."))
                    .font(t.ui(11)).foregroundStyle(.secondary)
            }
            Section(L("Actualizaciones")) {
                Toggle(L("Buscar versiones nuevas automáticamente (una vez al día)"), isOn: $s.autoUpdateCheck)
                HStack {
                    Text(L("Versión \(UpdateCheck.currentVersion == "0" ? "dev" : UpdateCheck.currentVersion)")).font(t.ui(11)).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Buscar ahora")) { model.checkForUpdates() }
                }
            }
            Section(L("Conexiones")) {
                Toggle(L("Enviar el idioma del Mac a los servidores (LANG, LC_*)"), isOn: $s.sendLocale)
                Toggle(L("Reutilizar la conexión al salto"), isOn: $s.shareJump).help(L("Las pestañas que pasan por el mismo salto usan una sola conexión a él (abierta 2 min tras cerrar la última): no se vuelven a autenticar en el bastión."))
                Text(L("Desactivado, los servidores usan su propio idioma y no salen avisos como «setlocale: LC_CTYPE». Se aplica a las conexiones nuevas."))
                    .font(t.ui(11)).foregroundStyle(.secondary)
            }
            Section(L("Ventana")) {
                Toggle(L("Mostrar la lista de sesiones"), isOn: $s.sidebarVisible)
                Toggle(L("Efecto CRT en la portada (rejilla y líneas de barrido)"), isOn: $s.crtEffect)
            }
        }
        .formStyle(.themed)
    }
}

// MARK: - terminal

/// Historial (scrollback) y ratón de las terminales.
struct TerminalSettings: View {
    @Environment(\.theme) private var t
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var s = model.settings
        Form {
            Section(L("Historial")) {
                ThemedPicker(L("Líneas guardadas por pestaña"), selection: $s.scrollback) { o in
                    if !TerminalHistory.options.contains(s.scrollback) { o.append((s.scrollback, TerminalHistory.label(s.scrollback))) }
                    for n in TerminalHistory.options { o.append((n, TerminalHistory.label(n))) }
                }
                Text(L("Las que puedes volver a ver subiendo con la rueda o la barra. Se aplica también a las pestañas abiertas: si bajas el número, se pierden las más antiguas que no quepan."))
                    .font(t.ui(11)).foregroundStyle(.secondary)
                if TerminalHistory.mayBeSlow(s.scrollback) {
                    Text("⚠ " + TerminalHistory.warning(s.scrollback)).font(t.ui(11)).foregroundStyle(.orange)
                }
            }
            Section(L("Ratón")) {
                Toggle(L("Copiar al seleccionar"), isOn: $s.copyOnSelect)
                Toggle(L("Pegar con clic derecho"), isOn: $s.pasteOnRightClick)
                Text(L("Como en PuTTY o SecureCRT. El clic derecho pega igual que ⌘V; con ⌃ o ⌥ abre el menú de siempre."))
                    .font(t.ui(11)).foregroundStyle(.secondary)
                LabeledContent(L("Separadores de palabra")) {
                    HStack(spacing: 6) {
                        TextField("", text: $s.wordSeparators, prompt: Text(L("sólo los espacios")))
                            .font(.system(size: 12, design: .monospaced)).frame(maxWidth: 380)
                        if s.wordSeparators != WordSelection.defaultSeparators {
                            Button { s.wordSeparators = WordSelection.defaultSeparators } label: { Image(systemName: "arrow.uturn.backward") }
                                .buttonStyle(.borderless).help(L("Volver a los de serie")).accessibilityLabel(L("Volver a los de serie"))
                        }
                    }
                }
                Text(L("Un doble clic elige hasta un espacio o uno de estos signos. Con los de serie, una IP, una interfaz, una MAC o una ruta salen enteras; añade el punto o la barra si las quieres por partes."))
                    .font(t.ui(11)).foregroundStyle(.secondary)
                Text(L("Selección rectangular: mantén ⌥ y arrastra para elegir sólo unas columnas (p. ej. las IP de un «show ip interface brief»); ⌘C la copia."))
                    .font(t.ui(11)).foregroundStyle(.secondary)
            }
            ScreenFilterSection()
            Section(L("Pegar")) {
                Toggle(L("Revisar antes de pegar"), isOn: $s.pasteReview)
                ThemedPicker(L("Si tiene más de"), selection: $s.pasteReviewLines) { o in
                    if !PasteReview.thresholds.contains(s.pasteReviewLines) { o.append((s.pasteReviewLines, L("\(String(s.pasteReviewLines)) líneas"))) }
                    for n in PasteReview.thresholds { o.append((n, n == 1 ? L("1 línea") : L("\(String(n)) líneas"))) }
                }
                .disabled(!s.pasteReview)
                Text(L("Con ⌘V, «Pegar» o el clic derecho, sale una ventana con el texto si pasa de ese número de líneas o lleva órdenes peligrosas (reload, clear ip bgp…). Sólo pregunta: al aceptar se pega entero y de golpe. Apagado, nunca sale, ni con órdenes peligrosas."))
                    .font(t.ui(11)).foregroundStyle(.secondary)
            }
        }
        .formStyle(.themed)
        // (capturas: «settings:terminal:pegar», con la sección Pegar, la última, a la vista)
        .defaultScrollAnchor(ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT_ACTION"] == "settings:terminal:pegar" ? .bottom : nil,
                            for: .initialOffset)
        .onChange(of: s.scrollback) { model.applyScrollback() }
    }
}

// MARK: - botones (la barra)

struct ButtonSettings: View {
    var body: some View { ButtonEditor() }
}
