import NetDeckCore
import WinUI

/// Ajustes → Resaltado (`HighlightSettings`, `HighlightColorsSection` y `HighlightRuleList` del Mac). Lo que se hace con las
/// reglas y lo que se dice después es de `HighlightRuleActions`. // no verificado en Windows
@MainActor
final class PaginaResaltado: PaginaAjustes {
    private let acciones = HighlightRuleActions()
    private lazy var mirar = Pintor { [weak self] in
        _ = self?.acciones.message
        self?.f.pintar()
    }
    private var host: HighlightRuleActions.Host { app.reglasResaltado }

    override func abrir() -> FrameworkElement? {
        defer { mirar.ya() }
        return super.abrir()
    }

    override func rellenar() {
        let t = tema.solid
        reglasYVista(t)
        colores(t)
        reglas()
    }

    private func reglasYVista(_ t: Theme) {
        let e = f.e, app = app
        let editor = e.boton(L("Abrir en el editor…"), id: "Ajustes_ReglasEnEditor") { app.personalizarResaltado() }
        ToolTipService.setToolTip(editor, L("Crea una copia personalizada (si no la hay) y la abre en tu editor de texto"))
        let recargar = e.boton(L("Recargar"), id: "Ajustes_RecargarResaltado") { [weak self] in
            app.reloadHighlight()
            self?.pintar()
        }
        f.apartado(L("Resaltado tipo ChromaTerm"), [
            interruptor(L("Resaltar la salida de los equipos"), id: "Ajustes_Resaltado", \.resaltado),
            e.fila(L("Reglas"), f.desplegable(L("Reglas"), id: "Resaltado_Origen", { HighlightSource.allCases.map { ($0.rawValue, $0.label) } },
                                              enlace(\.origenResaltado))),
            f.nota { (HighlightSource(rawValue: app.settings.origenResaltado) ?? .auto).explanation },
            interruptor(L("Con los colores del tema"), id: "Resaltado_ColoresDelTema", \.coloresResaltadoDelTema),
            f.ruta(tamano: 11, con: [editor, recargar]) { AppPaths.tilde(app.urlReglasActivas().path) },
            f.nota(e.mal) {
                let problemas = app.highlightConfig?.problems ?? []
                return problemas.isEmpty ? nil : L("No se han podido leer: ") + problemas.joined(separator: " · ")
            },
        ], pie: L("Mismo formato que ChromaTerm (description, regex, color «f.cyan bold», exclusive). ")
            + L("No toca los colores que ya pone el equipo ni las pantallas completas (vi, less, top)."))

        let muestra = MuestraResaltado.vista("", ajustes: ajustes, estilo: EstiloMac(tema: t), con: nil, paleta: [:])
        f.alPintar {
            guard let bloque = muestra.child as? TextBlock else { return }
            let c = app.configResaltado(para: t)
            MuestraResaltado.pintar(bloque, HighlightSample.text,
                                    con: app.settings.resaltado ? Highlighter(rules: c.rules, palette: c.palette) : nil, paleta: c.palette)
        }
        f.apartado(L("Vista previa"), [muestra])
    }

    // MARK: - los colores con nombre

    private func colores(_ t: Theme) {
        let e = f.e, app = app
        let volver = e.boton(L("Volver a los del tema"), id: "Resaltado_Restablecer") {
            app.cambiarAjustes { $0.coloresResaltado[t.id] = nil }
        }
        f.alPintar { volver.isEnabled = app.settings.coloresResaltado[t.id]?.isEmpty == false }
        let lista = f.lista({
            let c = app.configResaltado(para: t)
            return HighlightSwatch.all(c.palette, on: t, custom: app.settings.coloresResaltado[t.id], rules: c.rules)
        }) { [weak self] muestras in
            [EstiloMac.cuadricula(muestras.compactMap { self?.celda($0, t) }, columnas: 2, hueco: (12, 8))]
        }
        apartado([e.encabezado(L("Colores del resaltado (tema «\(t.name)»)")), volver], lista,
                 pie: [f.nota(L("Sólo cambian el texto que colorea el resaltado en el terminal, y sólo con este tema: la interfaz y los demás temas siguen igual. Las reglas piden el hueco («f.green»): aquí eliges su color, el nombre de al lado dice el que se ve y debajo sale qué reglas lo usan."))])
    }

    /// El nombre del color que lleva, en ese color y sobre el fondo del terminal: así se ve si se lee; debajo, el hueco con el
    /// que lo piden las reglas y cuáles son.
    private func celda(_ s: HighlightSwatch, _ t: Theme) -> FrameworkElement {
        let e = f.e, app = app, n = s.name
        let selector = e.muestra(s.color, ayuda: L("Elegir el color de «f.\(n)»")) {
            app.elegirColor(s.color) { nuevo in
                if let nuevo { app.cambiarAjustes { $0.coloresResaltado[t.id, default: [:]][n] = nuevo.description } }
            }
        }
        AutomationProperties.setName(selector, L("«f.\(n)»: \(s.color.nombre)"))
        AutomationProperties.setHelpText(selector, s.uses)
        AutomationProperties.setAutomationId(selector, "Resaltado_Color_\(n)")

        let nombre = EstiloMac.letra(s.color.nombre, tamano: 12, peso: 700, color: EstiloMac.pincel(s.readable ? s.color : t.text))
        nombre.fontFamily = EstiloMac.fuenteMono
        let caja = Border()
        caja.child = nombre
        caja.background = EstiloMac.pincel(t.background)
        caja.padding = Thickness(left: 6, top: 2, right: 6, bottom: 2)
        caja.cornerRadius = EstiloMac.radio(4)
        caja.horizontalAlignment = .left
        if !s.readable {
            caja.borderBrush = EstiloMac.pincel(t.dim)
            caja.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        }
        let hueco = EstiloMac.letra("f.\(n)", tamano: 10, color: e.apagado)
        hueco.fontFamily = EstiloMac.fuenteMono
        let usos = e.parrafo(s.uses.isEmpty ? L("Ninguna regla lo usa") : s.uses, tamano: 10, apagado: true)
        usos.maxLines = 2
        usos.textTrimming = .characterEllipsis
        if !s.uses.isEmpty { ToolTipService.setToolTip(usos, s.uses) }
        for texto in [hueco, usos] { texto.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0) }
        let textos = StackPanel()
        textos.spacing = 1
        textos.maxWidth = 230                                // (en una fila, sin él no se parte en líneas)
        for pieza in [caja, hueco, usos] as [FrameworkElement] { textos.children.append(pieza) }

        var piezas: [FrameworkElement] = [selector, textos]
        if s.custom {
            piezas.append(e.botonSuelto(Glifo.deshacer, L("Volver al color del tema"), id: "Resaltado_Volver_\(n)", tamano: 11) {
                app.cambiarAjustes {
                    $0.coloresResaltado[t.id]?[n] = nil
                    if $0.coloresResaltado[t.id]?.isEmpty == true { $0.coloresResaltado[t.id] = nil }
                }
            })
        }
        let fila = e.enLinea(piezas, separacion: 6)
        for pieza in piezas { pieza.verticalAlignment = .top }
        return fila
    }

    // MARK: - las reglas

    /// Lo que enseña la fila de una regla.
    private struct Fila: Equatable {
        let nombre: String
        let expresion: String
    }

    private func reglas() {
        let e = f.e, app = app
        let titulo = e.encabezado("")
        let anadir = e.boton("", id: "Resaltado_AnadirDeSerie") { [weak self] in self.map { $0.acciones.addMissing($0.host) } }
        ToolTipService.setToolTip(anadir, L("Reglas que trae la app y no están en las tuyas; las tuyas no cambian"))
        f.alPintar {
            let libro = app.libroResaltado(), faltan = libro.missingBundled.count
            titulo.text = L("Reglas (\(libro.config.rules.count))")
            e.rotular(anadir, L("Añadir las nuevas de serie (\(faltan))"))
            anadir.visibility = faltan == 0 ? .collapsed : .visible
        }
        let nueva = e.boton(L("Nueva regla…"), id: "Resaltado_NuevaRegla") { [weak self] in self?.editar(nil) }
        let restaurar = e.boton(L("Restaurar las de serie…"), id: "Resaltado_Restaurar") { [weak self] in
            self.map { $0.acciones.restore($0.host) }
        }
        let lista = f.lista({ app.libroResaltado().config.rules.map { Fila(nombre: $0.description, expresion: $0.source) } }) { [weak self] filas in
            filas.enumerated().compactMap { self?.fila($0, $1, de: filas.count) }
        }
        let dicho = f.nota { [acciones] in acciones.message.isEmpty ? nil : acciones.message }
        f.alPintar { [acciones] in dicho.foreground = acciones.failed ? e.mal : e.apagado }
        apartado([titulo, anadir, nueva, restaurar], lista,
                 pie: [dicho, f.nota(L("Van por orden: la primera que encaja colorea. Al cambiar algo se guardan en tu archivo personalizado."))])
    }

    private func fila(_ i: Int, _ r: Fila, de total: Int) -> FrameworkElement {
        let e = f.e, app = app, nombre = r.nombre
        let expresion = EstiloMac.letra(r.expresion, tamano: 10, color: e.apagado)
        expresion.fontFamily = EstiloMac.fuenteMono
        expresion.textTrimming = .characterEllipsis
        let textos = StackPanel()
        textos.spacing = 2
        textos.children.append(e.parrafo(nombre))
        textos.children.append(expresion)
        let encendida = f.interruptor(Enlace(leer: { !app.settings.reglasApagadas.contains(nombre) }, escribir: { si in
            app.cambiarAjustes { if si { $0.reglasApagadas.remove(nombre) } else { $0.reglasApagadas.insert(nombre) } }
        }))
        AutomationProperties.setName(encendida, nombre)
        AutomationProperties.setAutomationId(encendida, "Regla_\(i)")
        let editar = e.botonSuelto(Glifo.editar, L("Editar la regla"), id: "Regla_Editar_\(i)") { [weak self] in self?.editar(i) }
        let mas = e.botonSuelto(Glifo.masOpciones, nombre, id: "Regla_Mas_\(i)") {}
        mas.flyout = MenuTema.alAbrir { [weak self] in
            guard let self else { return [] }
            return [.orden(L("Duplicar")) { self.acciones.duplicate(i, self.host) },
                    .orden(L("Subir"), activa: i > 0) { self.acciones.move(i, by: -1, self.host) },
                    .orden(L("Bajar"), activa: i < total - 1) { self.acciones.move(i, by: 1, self.host) },
                    .separador,
                    .orden(L("Borrar…")) { self.acciones.delete(i, self.host) }]
        }
        for pieza in [textos, encendida] as [FrameworkElement] { pieza.verticalAlignment = .center }
        let fila = PiezasExplorador.enFila([(.star, [textos]), (.auto, [encendida]), (.auto, [e.enLinea([editar, mas])])])
        fila.columnSpacing = 8
        return fila
    }

    /// `i` nil: una nueva.
    private func editar(_ i: Int?) {
        let reglas = app.libroResaltado().config.rules, regla = i.flatMap { reglas.indices.contains($0) ? reglas[$0] : nil }
        app.editorRegla.abrir(regla, ocupadas: reglas.takenDescriptions(except: regla)) { [weak self] nueva in
            self.map { $0.acciones.store(nueva, at: i, $0.host) }
        }
    }

    // MARK: -

    /// Un apartado con botones en la cabecera, una lista y el pie en varias líneas.
    private func apartado(_ cabecera: [FrameworkElement], _ lista: StackPanel, pie: [FrameworkElement]) {
        f.apartado(cabecera, [lista]).last?.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        let abajo = StackPanel()
        abajo.spacing = 4
        abajo.margin = Thickness(left: 4, top: -12, right: 0, bottom: 0)   // (a 6 de la tarjeta, no a los 18 entre apartados)
        for linea in pie { abajo.children.append(linea) }
        f.vista.children.append(abajo)
    }
}
