import AppKit
import NetDeckCore
import Observation
import SwiftUI

/// Asistente de instalación: doble clic en la app (desde el DMG o Descargas) → copiarla a Aplicaciones, elegir temas,
/// fuentes, contraseñas y resaltado. También desde el menú, para volver a elegir.
@MainActor @Observable
final class SetupWizard {
    var step = SetupStep.welcome
    var destination: URL
    /// El tema que se usará (todos vienen con la app: sólo se elige).
    var active: String
    /// El que se ve en la vista previa (al pasar por encima).
    var hovered: String?
    var terminalFont: String
    var uiFont: String
    var fontsToInstall: Set<String> = []
    var sessionAuto: Bool
    var deviceMode: PasswordAutomation.Mode
    var highlight: Bool
    var log: [String] = []
    var running = false
    var finished = false

    let bundleURL = Bundle.main.bundleURL
    let brew = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].contains(where: FileManager.default.fileExists)
    static let userApplications = AppPaths.home.appendingPathComponent("Applications")

    /// Abierta desde fuera de Aplicaciones (DMG, Descargas…): hay que instalarla.
    static var needsInstall: Bool {
        let u = Bundle.main.bundleURL
        return u.pathExtension == "app" && !isInstalled(u)
    }

    /// La app no se ha abierto nunca en este Mac (ni ventana guardada ni asistente visto; quien ya la usaba y se
    /// actualiza no lo vuelve a ver). Las capturas lo saltan con «-asistenteVisto YES».
    static var firstLaunch: Bool {
        let d = UserDefaults.standard
        return !d.bool(forKey: seenKey) && d.object(forKey: "NSWindow Frame main") == nil
    }
    static let seenKey = "asistenteVisto"

    static func isInstalled(_ u: URL) -> Bool {
        let p = u.resolvingSymlinksInPath().path
        return p.hasPrefix("/Applications/") || p.hasPrefix(userApplications.resolvingSymlinksInPath().path + "/")
    }

    var isAppBundle: Bool { bundleURL.pathExtension == "app" }
    var needsCopy: Bool { isAppBundle && !Self.isInstalled(bundleURL) }
    var installedApp: URL { destination.appendingPathComponent("Terminal NetDeck.app") }

    init(model: AppModel) {
        destination = FileManager.default.isWritableFile(atPath: "/Applications") ? URL(fileURLWithPath: "/Applications")
                                                                                  : Self.userApplications
        let s = model.settings
        active = model.themes.current.id
        terminalFont = s.fontFamily
        uiFont = s.uiFontFamily
        sessionAuto = s.sessionAutoPassword
        deviceMode = s.devicePasswordMode
        highlight = s.highlightEnabled
    }

    /// El tema con el que se ve el asistente (cambia en vivo al elegir).
    func previewTheme(_ model: AppModel) -> Theme { model.themes.theme(id: active) ?? .builtIn }

    func run(_ model: AppModel) async {
        running = true
        log = []
        let fm = FileManager.default
        if needsCopy {
            do {
                if fm.fileExists(atPath: installedApp.path) {                                       // (versión anterior)
                    // (sólo se cambia la app, pero antes la copia de tus datos: si no se puede hacer, no se instala)
                    try DataBackup.standard.snapshotBeforeInstall(reason: "instalar")
                }
                // (copia entera aparte y luego cambio de nombre: si falla, sigue la de antes)
                let (app, bundle) = (installedApp, bundleURL)
                try await Task.detached { try AppInstall.replace(app, with: bundle) }.value
                log.append(L("✓ App instalada en \(AppPaths.tilde(installedApp.path))"))
            } catch {
                log.append(L("✗ No se ha podido copiar la app: \(error.localizedDescription)"))
                running = false
                return
            }
        }
        for f in fontsToInstall.sorted() where !Fonts.isInstalled(f) {
            log.append(L("… fuente «\(f)»"))
            log.append(await Fonts.install(f) ? L("✓ Fuente «\(f)» instalada") : L("✗ Fuente «\(f)»: no se ha podido (Homebrew)"))
        }
        let s = model.settings
        s.sessionAutoPassword = sessionAuto
        s.devicePasswordMode = deviceMode
        s.highlightEnabled = highlight
        s.fontFamily = terminalFont
        s.uiFontFamily = uiFont
        model.selectTheme(active)
        model.applyPasswordModes()
        UserDefaults.standard.set(true, forKey: "configured")
        UserDefaults.standard.set(true, forKey: Self.seenKey)
        log.append(L("✓ Ajustes guardados · tema «\(model.themes.current.name)»"))
        running = false
        finished = true
    }

    /// Abre la instalada (otra instancia) y cierra ésta (la del DMG).
    func launchInstalled() {
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: installedApp, configuration: cfg) { _, _ in
            Task { @MainActor in
                AppDelegate.quitWithoutAsking = true
                NSApp.terminate(nil)
            }
        }
    }
}

// MARK: - vista

extension SetupStep {
    var icon: String {
        switch self {
        case .welcome: "sparkles"
        case .howto: "questionmark.circle.fill"
        case .place: "folder.fill"
        case .themes: "paintpalette.fill"
        case .fonts: "textformat"
        case .passwords: "key.fill"
        case .highlight: "highlighter"
        case .install: "arrow.down.app.fill"
        }
    }
}

struct SetupView: View {
    @Environment(AppModel.self) private var model
    @Stored private var wizard: SetupWizard?

    var body: some View {
        Group {
            if let w = wizard {
                SetupContent(wizard: w, start: start)
                    .environment(\.theme, w.previewTheme(model))
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            guard wizard == nil else { return }
            let w = SetupWizard(model: model)
            // (desarrollo: NETDECK_SNAPSHOT_ACTION=setup:3 abre ese paso)
            if let a = ProcessInfo.processInfo.environment["NETDECK_SNAPSHOT_ACTION"], a.hasPrefix("setup:"),
               let n = Int(a.dropFirst(6)), let st = SetupStep(rawValue: n) { w.step = st }
            wizard = w
        }
    }

    private func start() {
        UserDefaults.standard.set(true, forKey: SetupWizard.seenKey)
        model.showSetup = false
    }
}

struct SetupContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Bindable var wizard: SetupWizard
    let start: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            rail
            NeonLine(vertical: true, color: t.panel)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(wizard.step.title.uppercased()).font(t.ui(20, .heavy)).tracking(3)
                        .foregroundStyle(SwiftUI.Color(t.accent))
                        .shadow(color: SwiftUI.Color(t.accent).opacity(0.6), radius: t.glow(6))
                    Text(wizard.step.subtitle(finished: wizard.finished)).font(t.ui(11.5)).foregroundStyle(SwiftUI.Color(t.dim))
                }
                .padding(.horizontal, 28)
                .padding(.top, 36)
                .padding(.bottom, 14)
                ScrollView { page.padding(.horizontal, 28).padding(.bottom, 20) }
                NeonLine(color: t.panel)
                footer
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(SwiftUI.Color(t.background))
        .foregroundStyle(SwiftUI.Color(t.text))
        .tint(SwiftUI.Color(t.accent))
        .preferredColorScheme(t.isLight ? .light : .dark)
        .animation(.easeOut(duration: 0.2), value: wizard.active)
        // (tarjetas, casillas y la barra de arrastrar atienden también el clic que trae la ventana delante, ver `pressable`)
        .allowsWindowActivationEvents()
    }

    // MARK: barra de pasos

    private var rail: some View {
        VStack(alignment: .leading, spacing: 4) {
            Brand().padding(.bottom, 22).padding(.top, 44)
            ForEach(SetupStep.allCases) { s in
                let current = s == wizard.step, done = s.rawValue < wizard.step.rawValue
                Button { if !wizard.running { wizard.step = s } } label: {
                    HStack(spacing: 10) {
                        Image(systemName: done ? "checkmark.circle.fill" : s.icon)
                            .frame(width: 18)
                            .foregroundStyle(SwiftUI.Color(current ? t.accent : (done ? t.good : t.dim)))
                        Text(s.title).font(t.ui(12.5, current ? .bold : .regular))
                            .foregroundStyle(SwiftUI.Color(current ? t.text : t.dim))
                        Spacer()
                    }
                    .padding(.vertical, 7)
                    .padding(.horizontal, 10)
                    .background(RoundedRectangle(cornerRadius: 6).fill(SwiftUI.Color(t.panel).opacity(current ? 0.8 : 0)))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(SwiftUI.Color(t.accent)).frame(width: 2).opacity(current ? 1 : 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Text(UpdateCheck.currentVersion == "0" ? "dev" : "v\(UpdateCheck.currentVersion)").font(t.ui(9.5)).foregroundStyle(SwiftUI.Color(t.dim)).padding(.bottom, 16)
        }
        .padding(.horizontal, 14)
        .frame(width: 230)
        .background(SwiftUI.Color(t.bar).gesture(WindowDragGesture()))
    }

    private var footer: some View {
        HStack {
            if wizard.step == .welcome {
                Button(wizard.needsCopy ? L("Probar sin instalar") : L("Omitir"), action: start).buttonStyle(.plain).font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim))
            }
            Spacer()
            if wizard.step != .welcome, !wizard.finished {
                NeonButton(title: L("Atrás"), icon: "chevron.left") { go(-1) }.disabled(wizard.running)
            }
            if wizard.step == .install {
                if wizard.finished {
                    NeonButton(title: wizard.needsCopy ? L("Abrir Terminal NetDeck") : L("Empezar"), icon: "play.fill",
                               tint: t.good, active: true) {
                        wizard.needsCopy ? wizard.launchInstalled() : start()
                    }
                } else {
                    NeonButton(title: wizard.running ? L("Instalando…") : L("Instalar"), icon: "arrow.down.app.fill", active: true) {
                        Task { await wizard.run(model) }
                    }
                    .disabled(wizard.running)
                }
            } else {
                NeonButton(title: L("Siguiente"), icon: "chevron.right", active: true) { go(1) }
            }
        }
        .padding(.horizontal, 28)
        .frame(height: 64)
    }

    private func go(_ d: Int) {
        if let s = SetupStep(rawValue: wizard.step.rawValue + d) { wizard.step = s }
    }

    // MARK: páginas

    @ViewBuilder private var page: some View {
        switch wizard.step {
        case .welcome: welcome
        case .howto: howto
        case .place: place
        case .themes: themes
        case .fonts: fonts
        case .passwords: passwords
        case .highlight: highlightPage
        case .install: install
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 22) {
            PixelBanner(text: L("NETDECK"), cell: 13).padding(.top, 10)
            VStack(alignment: .leading, spacing: 9) {
                ForEach(SetupStep.intro, id: \.self) { Text($0) }
            }
            .font(t.ui(13))
            ForEach(SetupStep.found(configured: FileManager.default.fileExists(atPath: AppPaths.netdeck.path),
                                    sessions: model.sessions.profiles.count, theme: model.themes.current.name,
                                    source: AppPaths.tilde(model.settings.sshConfigURL.path)), id: \.title) { card($0.title, $0.detail, t.good) }
        }
    }

    /// Las tres cosas del primer día, antes de elegir nada.
    private var howto: some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(zip(["plus.circle.fill", "cursorarrow.click", "key.fill"], SetupStep.basics)), id: \.0) { icon, note in
                howtoStep(icon, note.title, note.detail)
            }
        }
    }

    private func howtoStep(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 20)).foregroundStyle(SwiftUI.Color(t.accent2)).frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(t.ui(14, .bold))
                Text(detail).font(t.ui(13))
            }
        }
    }

    private var place: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !wizard.isAppBundle {
                card(L("Desde «swift run»"), L("No hay .app que copiar: para instalarla usa ./install.sh (o ./install.sh --dmg). ")
                     + L("Puedes seguir para elegir temas y ajustes."), t.warning)
            } else if !wizard.needsCopy {
                card(L("Ya instalada"), wizard.bundleURL.path, t.good)
            } else {
                choice("/Applications", L("Para todos los usuarios del Mac"), URL(fileURLWithPath: "/Applications"),
                       enabled: FileManager.default.isWritableFile(atPath: "/Applications"))
                choice("~/Applications", L("Sólo para ti"), SetupWizard.userApplications, enabled: true)
                Text(L("Si ya había una versión instalada, se sustituye. Tus temas, ajustes y contraseñas se conservan."))
                    .font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim))
            }
        }
    }

    private var themes: some View {
        VStack(alignment: .leading, spacing: 16) {
            ThemePreview(theme: model.themes.theme(id: wizard.hovered ?? wizard.active) ?? .builtIn)
                .frame(height: 230)
            neonSuggestions
            ThemeGallery(active: wizard.active, select: { wizard.active = $0 }, hover: { wizard.hovered = $0 })
        }
    }

    /// De serie va Liquid Glass; los de neón de NetDeck se sugieren aparte, arriba, para elegirlos de un clic.
    @ViewBuilder private var neonSuggestions: some View {
        let neon = Theme.neonSuggestions(in: model.themes.all.map(\.theme))
        if !neon.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(L("¿PREFIERES NEÓN?")).font(t.ui(10, .bold)).tracking(2.5)
                        .foregroundStyle(SwiftUI.Color(t.accent))
                    Rectangle().fill(SwiftUI.Color(t.accent).opacity(0.25)).frame(height: 1)
                }
                Text(L("De serie va Liquid Glass. Estos son los de neón de NetDeck: clic para usar uno."))
                    .font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 186), spacing: 12)], spacing: 12) {
                    ForEach(neon, id: \.id) { th in
                        ThemeCard(theme: th, active: th.id == wizard.active, badge: nil)
                            .onTapGesture { wizard.active = th.id }
                            .onHover { wizard.hovered = $0 ? th.id : nil }
                            .pressable(th.name, selected: th.id == wizard.active) { wizard.active = th.id }
                    }
                }
            }
        }
    }

    private var fonts: some View {
        let families = Fonts.monospacedFamilies()
        let rec = wizard.previewTheme(model).recommendedFonts(in: model.themes.all.map(\.theme))
        let family = Fonts.terminalFamily(wizard.terminalFont, theme: wizard.previewTheme(model))
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                picker(L("Terminal"), $wizard.terminalFont, L("Automática (la del tema)"), families + rec.filter { !families.contains($0) })
                picker(L("Interfaz"), $wizard.uiFont, L("La del tema"), ["system"] + families)
            }
            // (la que va a salir no es la pedida: se marca para instalar, o se dice que falta Homebrew)
            if let wanted = family.wanted, wanted != family.used, !wizard.fontsToInstall.contains(wanted) {
                HStack {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(SwiftUI.Color(t.accent))
                    Text(L("«\(wanted)» no está instalada: se usa \(family.used ?? L("la monoespaciada del sistema"))")).font(t.ui(11.5))
                    Spacer()
                    if wizard.brew { Button(L("Instalar")) { wizard.fontsToInstall.insert(wanted) } }
                    else { Text(L("falta Homebrew")).font(t.ui(10.5)).foregroundStyle(SwiftUI.Color(t.dim)) }
                }
            }
            section(L("RECOMENDADAS POR TUS TEMAS"))
            ForEach(rec, id: \.self) { f in
                let ok = Fonts.isInstalled(f)
                HStack {
                    Image(systemName: ok ? "checkmark.circle.fill" : (wizard.fontsToInstall.contains(f) ? "checkmark.square.fill" : "square"))
                        .foregroundStyle(SwiftUI.Color(ok ? t.good : t.accent))
                    Text(f).font(ok ? .custom(f, size: 14) : t.ui(13))
                    Spacer()
                    Text(ok ? L("instalada") : (wizard.brew ? L("se instalará con Homebrew") : L("falta Homebrew")))
                        .font(t.ui(10.5)).foregroundStyle(SwiftUI.Color(t.dim))
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 7).fill(SwiftUI.Color(t.panel).opacity(0.5)))
                .contentShape(Rectangle())
                .onTapGesture {
                    guard !ok, wizard.brew else { return }
                    if wizard.fontsToInstall.contains(f) { wizard.fontsToInstall.remove(f) } else { wizard.fontsToInstall.insert(f) }
                }
            }
        }
        .onChange(of: wizard.terminalFont) { _, f in
            if !f.isEmpty, wizard.brew, !Fonts.isInstalled(f) { wizard.fontsToInstall.insert(f) }   // (la elegida, a instalar)
        }
    }

    private var passwords: some View {
        VStack(alignment: .leading, spacing: 14) {
            toggleCard(SetupStep.autoPassword, $wizard.sessionAuto)
            VStack(alignment: .leading, spacing: 8) {
                Text(L("Cuando ya estás en un equipo y saltas a otro escribiendo «ssh» o «telnet»")).font(t.ui(11.5, .bold)).foregroundStyle(SwiftUI.Color(t.accent2))
                ThemedSegmented("", selection: $wizard.deviceMode) { o in
                    o.append((PasswordAutomation.Mode.autoType, L("Ponerla sola")))
                    o.append((PasswordAutomation.Mode.suggest, L("Preguntarme antes (sale un botón)")))
                    o.append((PasswordAutomation.Mode.off, L("No hacer nada")))
                }
                Text(L("La app nunca pone la contraseña de un usuario distinto del que te piden."))
                    .font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim))
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 9).fill(SwiftUI.Color(t.panel).opacity(0.5)))
        }
    }

    private var highlightPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            toggleCard(SetupStep.highlightOutput, $wizard.highlight)
            HighlightPreview(enabled: wizard.highlight)
        }
    }

    private var install: some View {
        VStack(alignment: .leading, spacing: 10) {
            if wizard.log.isEmpty {
                ForEach(SetupStep.summary(place: wizard.needsCopy ? AppPaths.tilde(wizard.installedApp.path) : nil,
                                          theme: wizard.previewTheme(model).name, newFonts: wizard.fontsToInstall,
                                          sessionAuto: wizard.sessionAuto, deviceMode: wizard.deviceMode,
                                          highlight: wizard.highlight), id: \.title) { summary($0.title, $0.detail) }
            } else {
                ForEach(Array(wizard.log.enumerated()), id: \.offset) { _, l in
                    Text(l).font(t.ui(12))
                        .foregroundStyle(SwiftUI.Color(l.hasPrefix("✗") ? t.bad : (l.hasPrefix("✓") ? t.good : t.text)))
                }
                if wizard.running { ProgressView().controlSize(.small).padding(.top, 6) }
            }
        }
    }

    // MARK: piezas

    private func section(_ s: String) -> some View {
        HStack {
            Text(s).font(t.ui(10, .bold)).tracking(2.5).foregroundStyle(SwiftUI.Color(t.accent2))
            Rectangle().fill(SwiftUI.Color(t.accent2).opacity(0.25)).frame(height: 1)
        }
    }

    private func card(_ title: String, _ body: String, _ c: RGB) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(t.ui(12.5, .bold)).foregroundStyle(SwiftUI.Color(c))
            Text(body).font(t.ui(11.5)).foregroundStyle(SwiftUI.Color(t.text))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9).fill(SwiftUI.Color(c).opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(SwiftUI.Color(c).opacity(0.5)))
    }

    private func choice(_ title: String, _ sub: String, _ url: URL, enabled: Bool) -> some View {
        let on = wizard.destination == url
        return HStack(spacing: 12) {
            Image(systemName: on ? "largecircle.fill.circle" : "circle").foregroundStyle(SwiftUI.Color(t.accent))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(t.ui(13.5, .bold))
                Text(enabled ? sub : L("sin permiso de escritura")).font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim))
            }
            Spacer()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9).fill(SwiftUI.Color(t.panel).opacity(on ? 0.9 : 0.45)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(SwiftUI.Color(t.accent).opacity(on ? 0.8 : 0.15)))
        .opacity(enabled ? 1 : 0.4)
        .contentShape(Rectangle())
        .onTapGesture { if enabled { wizard.destination = url } }
    }

    private func toggleCard(_ note: SetupStep.Note, _ value: Binding<Bool>) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(note.title).font(t.ui(13.5, .bold))
                Text(note.detail).font(t.ui(11)).foregroundStyle(SwiftUI.Color(t.dim))
            }
            Spacer()
            Toggle("", isOn: value).toggleStyle(.switch).labelsHidden()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 9).fill(SwiftUI.Color(t.panel).opacity(0.5)))
    }

    private func picker(_ title: String, _ value: Binding<String>, _ auto: String, _ options: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased()).font(t.ui(10, .bold)).tracking(2).foregroundStyle(SwiftUI.Color(t.accent2))
            ThemedPicker("", selection: value) { o in
                o.append(("", auto))
                for x in options {
                    o.append((x, x == "system" ? L("Monoespaciada del sistema")
                                : Fonts.isInstalled(x) ? x : wizard.brew ? L("\(x) (se instalará)") : L("\(x) (no instalada)")))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summary(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k.uppercased()).font(t.ui(10, .bold)).tracking(2).foregroundStyle(SwiftUI.Color(t.accent2)).frame(width: 130, alignment: .leading)
            Text(v).font(t.ui(12.5))
        }
    }
}

/// Muestra de salida coloreada con las reglas activas y los colores que tocan.
/// Sin `.textSelection`: al cambiar las reglas, su capa de selección dejó la 1.2.4 colgada redibujando sin parar.
struct HighlightPreview: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    var enabled = true

    static var sample: String { HighlightSample.text }

    var body: some View {
        Text(attributed)
            .font(SwiftUI.Font(model.terminalFont))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SwiftUI.Color(t.background))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(SwiftUI.Color(t.panel)))
    }

    private var attributed: AttributedString {
        let cfg = model.highlightConfig
        let palette = model.highlightPalette(for: t)
        let h = Highlighter(rules: cfg.enabledRules(disabled: model.settings.highlightDisabled), palette: palette)
        return Self.render(Self.sample, with: enabled ? h : nil, palette: palette, theme: t)
    }

    /// Texto (varias líneas) coloreado con `h` (nil = sin resaltar). También para la vista previa del editor de reglas.
    static func render(_ text: String, with h: Highlighter?, palette: [String: RGB], theme t: Theme) -> AttributedString {
        var out = AttributedString()
        for span in HighlightSample.spans(text, with: h, palette: palette) {
            var a = AttributedString(span.text)
            a.foregroundColor = SwiftUI.Color(span.foreground ?? t.text)
            if let b = span.background { a.backgroundColor = SwiftUI.Color(b) }
            if span.underline { a.underlineStyle = .single }
            if span.bold || span.italic {
                a.inlinePresentationIntent = span.bold && span.italic ? [.stronglyEmphasized, .emphasized]
                    : span.bold ? .stronglyEmphasized : .emphasized
            }
            out += a
        }
        return out
    }
}
