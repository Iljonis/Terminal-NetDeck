import AppKit
import NetDeckCore
import SwiftUI

/// Buscar en TODOS los registros de las sesiones (como «buscar-registros» de NetDeck): una IP, una descripción, una MAC
/// en cualquier formato (aa:bb:cc:dd:ee:ff, aabb.ccdd.eeff, aa-bb-…)… y salen las líneas de todos los días y equipos.
/// Lo que pasa en ella está en `NetDeckCore.LogFinder` (lo mismo que en Windows); aquí sólo se pinta.
struct LogSearchSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View { LogSearchBody(finder: LogFinder(folder: model.settings.logURL)) }
}

private struct LogSearchBody: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var t
    @Stored var finder: LogFinder
    @FocusState private var focus: Focus?

    private enum Focus { case query, list }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SearchField(text: $finder.query, prompt: L("IP, MAC (cualquier formato), interfaz, texto…"))
                    .focused($focus, equals: .query)
                    .onSubmit(finder.search)
                    .onKeyPress(.downArrow) { focus = .list; return .handled }
                Button(L("Buscar"), action: finder.search)
                if finder.searching { ProgressView().controlSize(.small) }
            }
            options
            status
            HSplitView {
                List(finder.hits, selection: $finder.selected) { h in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.row(h, color: SwiftUI.Color(t.accent))).font(.system(.caption, design: .monospaced)).lineLimit(1)
                        Text(h.place).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .focused($focus, equals: .list)
                .onKeyPress(.return) { openLog(); return finder.current == nil ? .ignored : .handled }
                .frame(minWidth: 360)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(finder.context, id: \.number) { l in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(String(l.number)).foregroundStyle(.tertiary).frame(width: 40, alignment: .trailing)
                                Text(Self.highlighted(l.text.isEmpty ? " " : l.text, finder.matcher?.ranges(in: l.text) ?? [],
                                                      color: SwiftUI.Color(t.accent)))
                                    .foregroundStyle(l.isHit ? SwiftUI.Color(t.accent) : .primary)
                                    .fontWeight(l.isHit ? .semibold : .regular)
                            }
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .textSelection(.enabled)
                    .padding(8)
                }
                .frame(minWidth: 300)
            }
            HStack {
                if let h = finder.current {
                    Button(L("Abrir el registro")) { NSWorkspace.shared.open(h.file) }
                    Button(L("Mostrar en Finder")) { NSWorkspace.shared.activateFileViewerSelecting([h.file]) }
                    Button(L("Copiar línea")) { copy(h.text) }
                    Button(L("Copiar ruta")) { copy(h.file.path) }
                }
                Spacer()
                Button(L("Cerrar")) { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(width: 940, height: 600)
        .onAppear {
            focus = .query
            finder.onHits = { focus = .list }
            Task { await finder.loadHosts() }
            // (capturas: NETDECK_SNAPSHOT_ACTION=buscar-registros[:texto] abre la hoja y busca)
            let env = ProcessInfo.processInfo.environment
            if env["NETDECK_SNAPSHOT"] != nil, let a = env["NETDECK_SNAPSHOT_ACTION"], a.hasPrefix("buscar-registros") {
                finder.query = a.split(separator: ":", maxSplits: 1).dropFirst().first.map(String.init) ?? "192.0.2.1"
                finder.search()
            }
        }
        .onDisappear {
            finder.stop()
            finder.onHits = {}                  // (guarda esta vista, que guarda el buscador: no se soltarían nunca)
        }
    }

    /// Los interruptores, el equipo y el periodo.
    private var options: some View {
        HStack(spacing: 10) {
            option(L("Regex"), $finder.isRegex, L("Interpretar como expresión regular"))
            option(L("Mayúsculas"), $finder.caseSensitive, L("Distinguir mayúsculas de minúsculas"))
            option(L("Palabra"), $finder.wholeWord, L("Sólo palabras completas"))
            Spacer().frame(width: 6)
            Picker(L("Equipo"), selection: $finder.host) {
                ForEach(finder.hostOptions, id: \.value) { Text($0.label).tag($0.value) }
            }
            .frame(maxWidth: 260)
            Picker(L("Periodo"), selection: $finder.period) {
                ForEach(LogFinder.periodOptions, id: \.value) { Text($0.label).tag($0.value) }
            }
            .frame(maxWidth: 220)
            Spacer()
        }
        .toggleStyle(.button)
        .controlSize(.small)
    }

    /// Con los botones del tema, el encendido no se distinguía del apagado: se marca aquí.
    private func option(_ title: String, _ on: Binding<Bool>, _ help: String) -> some View {
        Toggle(title, isOn: on).help(help)
            .overlay {
                if on.wrappedValue {
                    RoundedRectangle(cornerRadius: t.cornerRadius ?? 5).fill(SwiftUI.Color(t.accent).opacity(0.25))
                        .strokeBorder(SwiftUI.Color(t.accent)).allowsHitTesting(false)
                }
            }
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(finder.status, id: \.text) { line in
                switch line.tone {
                case .quiet: Text(line.text).foregroundStyle(.secondary)
                case .warning: Text(line.text).foregroundStyle(.orange)
                case .failure: Text(line.text).foregroundStyle(.red)
                }
            }
        }
        .font(.caption)
        .lineLimit(1)
    }

    private func openLog() { if let h = finder.current { NSWorkspace.shared.open(h.file) } }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// El texto con los trozos que aciertan marcados (`ranges` en posiciones de carácter).
    nonisolated static func highlighted(_ text: String, _ ranges: [Range<Int>], color: SwiftUI.Color) -> AttributedString {
        var out = AttributedString(text)
        let chars = out.characters
        for r in ranges where r.upperBound <= chars.count {
            let lo = chars.index(chars.startIndex, offsetBy: r.lowerBound), hi = chars.index(chars.startIndex, offsetBy: r.upperBound)
            out[lo..<hi].backgroundColor = color.opacity(0.35)
        }
        return out
    }

    /// La fila de la lista (con el primer acierto a la vista).
    nonisolated static func row(_ h: LogHit, color: SwiftUI.Color) -> AttributedString {
        let p = h.preview()
        return highlighted(p.text, p.ranges, color: color)
    }
}
