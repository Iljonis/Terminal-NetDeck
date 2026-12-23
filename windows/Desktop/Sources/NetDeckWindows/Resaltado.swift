import Foundation
import NetDeckCore
import struct UWP.FontWeight
import WinUI

/// La muestra del resaltado en un `TextBlock` (`HighlightSample.spans`): Ajustes, el asistente y el editor de reglas.
/// Un `Run` no tiene fondo: el de cada trozo va en un `TextHighlighter`, en las posiciones que da
/// `HighlightSample.backgrounds` sobre el texto que arma el propio bloque. // no verificado en Windows
enum MuestraResaltado {
    static func pintar(_ bloque: TextBlock, _ texto: String, con h: Highlighter?, paleta: [String: RGB]) {
        bloque.inlines.clear()
        bloque.textHighlighters.clear()
        let trozos = HighlightSample.spans(texto, with: h, palette: paleta)
        for trozo in trozos {
            let run = Run()
            run.text = trozo.text
            if let c = trozo.foreground { run.foreground = EstiloMac.pincel(c) }
            if trozo.bold { run.fontWeight = FontWeight(weight: 700) }
            if trozo.italic { run.fontStyle = .init(rawValue: 2) }
            if trozo.underline { run.textDecorations = .init(rawValue: 1) }
            bloque.inlines.append(run)
        }
        for fondo in HighlightSample.backgrounds(trozos, in: bloque.text) {
            let marca = TextHighlighter()
            marca.background = EstiloMac.pincel(fondo.color)
            if let c = fondo.foreground { marca.foreground = EstiloMac.pincel(c) } else { marca.foreground = bloque.foreground }
            marca.ranges.append(WinUI.TextRange(startIndex: Int32(fondo.start), length: Int32(fondo.length)))
            bloque.textHighlighters.append(marca)
        }
    }

    /// El bloque con la letra del terminal y el color del tema, sin nada escrito.
    static func bloque(_ ajustes: AjustesTerminal, _ e: EstiloMac) -> TextBlock {
        let t = TextBlock()
        t.fontFamily = Arranque.familia(ajustes.fuenteTerminal(e.tema))
        t.fontSize = Double(ajustes.tamano)
        t.textWrapping = .wrap
        t.foreground = e.texto
        return t
    }

    /// `HighlightPreview`: ya pintada, sobre el fondo del terminal.
    static func vista(_ texto: String, ajustes: AjustesTerminal, estilo e: EstiloMac, esquinas: Double = 6, con h: Highlighter?,
                      paleta: [String: RGB]) -> Border {
        let bloque = bloque(ajustes, e), caja = Border()
        pintar(bloque, texto, con: h, paleta: paleta)
        bloque.textTrimming = .characterEllipsis            // (sin sitio para todo, como el Mac: ninguna línea a medias)
        caja.child = bloque
        caja.padding = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        caja.background = e.fondo
        caja.borderBrush = e.panel
        caja.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        caja.cornerRadius = EstiloMac.radio(esquinas)
        return caja
    }
}

// MARK: - las reglas en la ventana

extension NetDeckWindows {
    /// Los archivos de reglas (`HighlightFiles`): el personalizado, el de NetDeck y el que va junto al exe.
    var archivosResaltado: HighlightFiles {
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
        return HighlightFiles(app: exe.appendingPathComponent("Resaltado/netdeck.yml"))
    }

    var highlightURL: URL { archivosResaltado.custom }

    /// El archivo que toca (en la demo, el personalizado está en memoria si se ha cambiado).
    func urlReglasActivas() -> URL {
        let archivos = archivosResaltado
        let origen = HighlightSource(rawValue: settings.origenResaltado) ?? .auto
        let enMemoria = isDemo && resaltadoDemo != nil
        return archivos.url(origen) { ($0 == archivos.custom && enMemoria) || FileManager.default.fileExists(atPath: $0.path) }
            ?? archivos.custom
    }

    func highlightText() throws -> String {
        let archivo = urlReglasActivas()
        if archivo == highlightURL, let resaltadoDemo { return resaltadoDemo }
        return try SafeFile.read(archivo) ?? "rules:\n"
    }

    /// Las reglas encendidas con los colores del tema `tema` (`HighlightConfig.palette(for:themeColors:custom:)`).
    func configResaltado(para tema: Theme) -> HighlightConfig {
        var cfg = highlightConfig ?? HighlightConfig()
        cfg.palette = cfg.palette(for: tema, themeColors: settings.coloresResaltadoDelTema, custom: settings.coloresResaltado[tema.id])
        cfg.rules = cfg.enabledRules(disabled: settings.reglasApagadas)
        return cfg
    }

    /// Todas las reglas (también las apagadas), las de serie y lo que guarda Ajustes de ellas.
    func libroResaltado() -> HighlightRuleBook {
        HighlightRuleBook(config: highlightConfig ?? HighlightConfig(), bundled: reglasDeSerie,
                          usingBundled: archivosResaltado.isApp(urlReglasActivas()),
                          disabled: settings.reglasApagadas, dismissed: settings.reglasDescartadas)
    }

    /// Escribe un cambio de Ajustes → Resaltado al archivo personalizado (con copia `.anterior`; en la demo, en
    /// memoria) y sus listas; a partir de ahí se usan esas reglas. nil = bien; si no, el error.
    func guardarResaltado(_ edit: HighlightRuleEdit) -> String? {
        var cambios = settings
        cambios.reglasDescartadas = edit.dismissed
        do {
            if isDemo { resaltadoDemo = edit.yaml } else {
                _ = AppPaths.ensure(highlightURL.deletingLastPathComponent())
                try SafeFile.backup(highlightURL)
                try SafeFile.write(edit.yaml, to: highlightURL)
            }
        } catch {
            ErrorLog.error("resaltado", "no se han podido guardar las reglas: \(error.localizedDescription)")
            saveAjustes(cambios)
            return error.localizedDescription
        }
        cambios.reglasApagadas = edit.disabled
        cambios.origenResaltado = HighlightSource.custom.rawValue
        saveAjustes(cambios)
        return nil
    }

    /// «Restaurar las de serie»: el archivo personalizado vuelve a ser el de la app y todas las reglas, encendidas.
    func restaurarResaltado() -> String? {
        guard let app = archivosResaltado.app, let texto = try? SafeFile.read(app) else {
            ErrorLog.error("resaltado", "no encuentro las reglas de la app (Resaltado/netdeck.yml)")
            return HighlightRuleError.noBundled.localizedDescription
        }
        return guardarResaltado(HighlightRuleBook.restoring(texto))
    }

    func aplicarResaltado(_ tab: PestanaTerminal) {
        tab.resaltar(settings.resaltado ? configResaltado(para: tab.temaPantalla ?? estilo.tema) : nil)
    }

    func reloadHighlight() {
        do {
            highlightConfig = try HighlightConfig(text: highlightText())
        } catch {
            highlightConfig = nil
            estado = error.localizedDescription
        }
        for tab in terminals { aplicarResaltado(tab) }
        for detached in ventanasPestana.values { aplicarResaltado(detached.session) }
    }

    /// «Abrir en el editor…» del Mac: una copia personalizada de las reglas activas (si no la hay), elegida, en tu editor.
    func personalizarResaltado() {
        let destino = highlightURL
        if !FileManager.default.fileExists(atPath: destino.path) {
            do {
                let texto = try highlightText()
                _ = AppPaths.ensure(destino.deletingLastPathComponent())
                try SafeFile.write(texto, to: destino)
            } catch {
                estado = L("No se puede guardar: \(error.localizedDescription)")
                return
            }
        }
        var cambios = settings
        cambios.origenResaltado = HighlightSource.custom.rawValue
        saveAjustes(cambios)
        reloadHighlight()
        abrirRuta(destino)
    }

    /// Lo que necesitan las acciones de la lista de reglas (`HighlightRuleActions`).
    @MainActor
    var reglasResaltado: HighlightRuleActions.Host {
        func guardar(_ cambio: () throws -> HighlightRuleEdit) -> String? {
            do { return guardarResaltado(try cambio()) } catch { return error.localizedDescription }
        }
        return .init(rules: { [self] in libroResaltado().config.rules }, missing: { [self] in libroResaltado().missingBundled },
                     save: { [self] reglas, renombradas in guardar { try libroResaltado().saving(reglas, renamed: renombradas) } },
                     addMissing: { [self] in guardar { try libroResaltado().addingMissingBundled() } },
                     restore: { [self] in restaurarResaltado() }, ask: .pregunta("Resaltado_Pregunta"))
    }
}
