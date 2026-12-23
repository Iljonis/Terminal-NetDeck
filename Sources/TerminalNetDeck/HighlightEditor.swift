import AppKit
import NetDeckCore
import SwiftUI

/// Lista de reglas de Ajustes → Resaltado: encender/apagar, editar, duplicar, ordenar, borrar, añadir y volver a las
/// de serie. Cualquier cambio se guarda en el archivo personalizado (`AppModel.saveHighlightRules`).
struct HighlightRuleList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var t
    @Stored private var editing: Target?
    @Stored private var actions = HighlightRuleActions()

    /// Qué se edita: una regla que ya está (su posición) o una nueva.
    struct Target: Identifiable {
        let id = UUID()
        let index: Int?
        let rule: HighlightRule?
    }

    var body: some View {
        let rules = model.highlightConfig.rules, host = host
        Section {
            ForEach(Array(rules.enumerated()), id: \.offset) { i, r in
                HStack(spacing: 8) {
                    Toggle(isOn: enabled(r)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.description)
                            Text(r.source).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    Button { editing = Target(index: i, rule: r) } label: { Image(systemName: "pencil") }
                        .buttonStyle(.borderless).help(L("Editar la regla"))
                    ThemedMenu {
                        Button(L("Duplicar")) { actions.duplicate(i, host) }
                        Button(L("Subir")) { actions.move(i, by: -1, host) }.disabled(i == 0)
                        Button(L("Bajar")) { actions.move(i, by: 1, host) }.disabled(i == rules.count - 1)
                        MenuDivider()
                        Button(L("Borrar…")) { actions.delete(i, host) }
                    } label: { Image(systemName: "ellipsis.circle") }.fixedSize()
                }
            }
        } header: {
            HStack {
                Text(L("Reglas (\(rules.count))"))
                Spacer()
                let missing = model.missingBundledRules
                if !missing.isEmpty {
                    Button(L("Añadir las nuevas de serie (\(missing.count))")) { actions.addMissing(host) }
                    .help(L("Reglas que trae la app y no están en las tuyas; las tuyas no cambian"))
                }
                Button(L("Nueva regla…")) { editing = Target(index: nil, rule: nil) }
                Button(L("Restaurar las de serie…")) { actions.restore(host) }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if !actions.message.isEmpty {
                    Text(actions.message).font(t.ui(11)).foregroundStyle(actions.failed ? .red : .secondary)
                }
                Text(L("Van por orden: la primera que encaja colorea. Al cambiar algo se guardan en tu archivo personalizado."))
                    .font(t.ui(11)).foregroundStyle(.secondary)
            }
        }
        .sheet(item: $editing) { target in
            HighlightRuleEditor(rule: target.rule, taken: rules.takenDescriptions(except: target.rule)) { new in
                actions.store(new, at: target.index, host)
            }
            .environment(model)
            .environment(\.theme, t)
        }
    }

    private func enabled(_ r: HighlightRule) -> Binding<Bool> {
        Binding(get: { !model.settings.highlightDisabled.contains(r.description) },
                set: { on in
                    if on { model.settings.highlightDisabled.remove(r.description) } else { model.settings.highlightDisabled.insert(r.description) }
                    model.applyHighlight()
                })
    }

    private var host: HighlightRuleActions.Host {
        .init(rules: { model.highlightConfig.rules }, missing: { model.missingBundledRules },
              save: { model.saveHighlightRules($0, renamed: $1) }, addMissing: { model.addMissingBundledRules() },
              restore: { model.restoreBundledHighlight() }, ask: .alert)
    }
}

/// Editar (o crear) una regla: descripción, expresión (se comprueba mientras se escribe), colores por grupo,
/// exclusiva y una vista previa con un texto de muestra que se puede cambiar.
struct HighlightRuleEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let isNew: Bool
    let onSave: (HighlightRule) -> Void
    @Stored private var draft: HighlightRuleDraft

    /// `taken`: las descripciones de las otras reglas.
    init(rule: HighlightRule?, taken: Set<String>, onSave: @escaping (HighlightRule) -> Void) {
        isNew = rule == nil
        self.onSave = onSave
        _draft = Stored(initialValue: HighlightRuleDraft(rule, taken: taken))
    }

    var body: some View {
        let th = model.themes.current
        let problem = draft.regexProblem, now = draft.rule, ready = draft.saveable
        VStack(spacing: 0) {
            Form {
                Section {
                    LabeledContent(L("Descripción")) { TextField("", text: $draft.name, prompt: Text(L("p. ej. VLAN"))).frame(maxWidth: 380) }
                    if let nameProblem = draft.nameProblem { Text(nameProblem).font(.caption).foregroundStyle(.red) }
                    LabeledContent(L("Expresión regular")) { TextField("", text: $draft.regex, prompt: Text(#"\bvlan\s?\d+\b"#)).frame(maxWidth: 380) }
                        .font(.body.monospaced())
                    if let problem {
                        Text("✗ " + problem).font(.caption).foregroundStyle(.red)
                    } else if let now {
                        Text(L("✓ Válida · \(now.groupCount) grupos")).font(.caption).foregroundStyle(.green)
                    }
                    Toggle(L("Exclusiva: lo que colorea ya no lo colorea ninguna regla de después"), isOn: $draft.exclusive)
                } header: { Text(isNew ? L("Nueva regla") : L("Editar la regla")) } footer: {
                    Text(L("Sintaxis de ChromaTerm/Python: (?i) sin distinguir mayúsculas, \\b borde de palabra, (…) grupos."))
                        .font(.caption)
                }
                Section {
                    ForEach($draft.rows) { $row in styleRow($row, groups: now?.groupCount ?? 0, palette: palette(th)) }
                    Button(L("Añadir color para un grupo")) { draft.addRow() }
                } header: { Text(L("Colores")) } footer: {
                    Text(L("Grupo 0 = todo el acierto. Los colores con nombre siguen al tema (si está activado «Con los colores del tema»)."))
                        .font(.caption)
                }
                Section(L("Vista previa (sólo esta regla)")) {
                    TextEditor(text: $draft.sample).themedEditor().font(.callout.monospaced()).frame(height: 90)
                    let h = now.map { Highlighter(rules: [$0], palette: palette(th)) }
                    Text(HighlightPreview.render(draft.sample, with: h, palette: palette(th), theme: th))
                        .font(SwiftUI.Font(model.terminalFont))
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(SwiftUI.Color(th.background))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    if let h {
                        let n = HighlightSample.coloredLines(draft.sample, with: h)
                        Text(L("Colorea \(n) líneas de la muestra")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.themed)
            HStack {
                Spacer()
                Button(L("Cancelar")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("Guardar")) {
                    if let ready {
                        onSave(ready)
                        dismiss()
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(ready == nil)
            }
            .padding(12)
        }
        .frame(width: 620, height: 680)
    }

    private func palette(_ th: Theme) -> [String: RGB] { model.highlightPalette(for: th) }

    @ViewBuilder
    private func styleRow(_ row: Binding<HighlightRuleDraft.Row>, groups: Int, palette: [String: RGB]) -> some View {
        HStack(spacing: 10) {
            ThemedPicker(L("Grupo"), selection: row.group) { o in
                for g in HighlightRule.groupChoices(groupCount: groups, current: row.wrappedValue.group) { o.append((g.group, g.label)) }
            }
            .frame(width: 120)
            colorPicker(L("Texto"), row.style.foreground, palette: palette)
            colorPicker(L("Fondo"), row.style.background, palette: palette)
            Toggle("B", isOn: row.style.bold).toggleStyle(.themedCheckbox).help(L("Negrita"))
            Toggle("I", isOn: row.style.italic).toggleStyle(.themedCheckbox).help(L("Cursiva"))
            Toggle("U", isOn: row.style.underline).toggleStyle(.themedCheckbox).help(L("Subrayado"))
            Spacer()
            Button { draft.rows.removeAll { $0.id == row.wrappedValue.id } } label: { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless).help(L("Quitar este color"))
        }
    }

    /// Colores con nombre de ChromaTerm (los del tema) o uno a mano («#rrggbb»).
    private func colorPicker(_ title: String, _ value: Binding<String?>, palette: [String: RGB]) -> some View {
        HStack(spacing: 4) {
            ThemedMenu {
                Button(L("Ninguno")) { value.wrappedValue = nil }
                MenuDivider()
                // (el color que se ve con este tema y, detrás, el hueco que se guarda en la regla: «rosa  f.cyan»)
                ForEach(HighlightStyle.colorNames, id: \.self) { n in
                    Button { value.wrappedValue = n } label: {
                        Label {
                            Text(verbatim: palette[n]?.nombre ?? n)
                                + Text(verbatim: "  f.\(n)").font(.caption.monospaced()).foregroundStyle(.secondary)
                        } icon: { Image(nsImage: Self.swatch(palette[n])) }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(nsImage: Self.swatch(HighlightStyle.color(value.wrappedValue, palette: palette)))
                    Text(verbatim: HighlightStyle.shortName(value.wrappedValue, palette: palette)).font(.caption.monospaced())
                        .lineLimit(1).frame(maxWidth: 80, alignment: .leading)
                }
            }
            .fixedSize()
            .help(value.wrappedValue.map { "\(title): \(HighlightStyle.fullName($0, palette: palette))" } ?? title)
            .accessibilityLabel(value.wrappedValue.map { "\(title): \(HighlightStyle.fullName($0, palette: palette))" } ?? title)
            ColorPicker(title, selection: Binding(
                get: { SwiftUI.Color(HighlightStyle.color(value.wrappedValue, palette: palette) ?? RGB(128, 128, 128)) },
                set: { c in
                    guard let s = NSColor(c).usingColorSpace(.sRGB) else { return }
                    func v(_ x: CGFloat) -> Double { Double(min(max(x, 0), 1) * 255) }     // (P3: fuera de 0…1)
                    value.wrappedValue = RGB(v(s.redComponent), v(s.greenComponent), v(s.blueComponent)).description
                }), supportsOpacity: false)
                .labelsHidden()
                .help(L("\(title): otro color (#rrggbb)"))
        }
    }

    /// Muestra de color para los menús (en macOS, los menús sólo pintan imágenes).
    static func swatch(_ c: RGB?) -> NSImage {
        NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in
            if let c { NSColor(c).setFill() } else { NSColor.clear.setFill() }
            let p = NSBezierPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), xRadius: 2, yRadius: 2)
            p.fill()
            NSColor.gray.setStroke()
            p.stroke()
            return true
        }
    }
}
