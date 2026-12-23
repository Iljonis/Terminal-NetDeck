import NetDeckCore
import WinUI

/// Editar o crear una regla (`HighlightRuleEditor` del Mac, 620×680), encima de Ajustes: descripción, expresión (se comprueba
/// mientras se escribe), colores por grupo, exclusiva y la vista previa con un texto que se puede cambiar. Lo que falta y la
/// regla que sale son de `HighlightRuleDraft`. // no verificado en Windows
@MainActor
final class EditorRegla {
    let view = ScrollViewer()
    private unowned let app: NetDeckWindows
    private var f = Formulario()
    private var borrador = HighlightRuleDraft(nil, taken: [])
    private var paleta: [String: RGB] = [:]
    private var alGuardar: (HighlightRule) -> Void = { _ in }
    /// La regla de ahora y si vale: compila la expresión, así que se mira una vez por pintada.
    private var ahora: HighlightRule?
    private var lista: HighlightRule?

    init(_ app: NetDeckWindows) {
        self.app = app
        view.verticalScrollBarVisibility = .disabled
        view.verticalScrollMode = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
        view.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key == .enter else { return }
            args.handled = true
            self?.guardar()
        }
    }

    /// `regla` nil: una nueva. `ocupadas`: las descripciones de las otras.
    func abrir(_ regla: HighlightRule?, ocupadas: Set<String>, alGuardar: @escaping (HighlightRule) -> Void) {
        borrador = HighlightRuleDraft(regla, taken: ocupadas)
        self.alGuardar = alGuardar
        f = Formulario()
        let e = f.e
        paleta = app.configResaltado(para: e.tema).palette
        datos(nueva: regla == nil)
        colores()
        muestra()
        let guardar = e.boton(L("Guardar"), id: "Regla_Guardar") { [weak self] in self?.guardar() }
        f.alPintar { [weak self] in guardar.isEnabled = self?.lista != nil }
        let pie = e.enLinea([e.boton(L("Cancelar"), id: "Regla_Cancelar") { [weak self] in self?.cancelar() }, guardar])
        pie.horizontalAlignment = .right
        pie.margin = Thickness(left: 12, top: 12, right: 12, bottom: 12)
        view.content = HojaConLista.enColumna([(HojaConLista.conScroll(f.vista), true), (pie, false)])
        pintar()
        app.mostrarSubhoja(view)
    }

    func cancelar() { app.mostrarSubhoja(nil) }

    func guardar() {
        guard let regla = borrador.saveable else { return }
        app.mostrarSubhoja(nil)
        alGuardar(regla)
    }

    private func pintar() {
        (ahora, lista) = (borrador.rule, borrador.saveable)
        f.pintar()
    }

    private func enlace<V>(_ campo: WritableKeyPath<HighlightRuleDraft, V>, _ deSerie: V) -> Enlace<V> {
        Enlace(leer: { [weak self] in self?.borrador[keyPath: campo] ?? deSerie }, escribir: { [weak self] in
            self?.borrador[keyPath: campo] = $0
            self?.pintar()
        })
    }

    private func datos(nueva: Bool) {
        let e = f.e
        let expresion = f.campo(enlace(\.regex, ""), #"\bvlan\s?\d+\b"#, id: "Regla_Expresion")
        expresion.fontFamily = EstiloMac.fuenteMono
        let vale = f.nota(e.bien) { [weak self] in self?.ahora.map { L("✓ Válida · \($0.groupCount) grupos") } }
        f.apartado(nueva ? L("Nueva regla") : L("Editar la regla"), [
            e.fila(L("Descripción"), campo: f.campo(enlace(\.name, ""), L("p. ej. VLAN"), id: "Regla_Descripcion")),
            f.nota(e.mal) { [weak self] in self?.borrador.nameProblem },
            e.fila(L("Expresión regular"), campo: expresion),
            f.nota(e.mal) { [weak self] in self?.borrador.regexProblem.map { "✗ " + $0 } },
            vale,
            e.fila(L("Exclusiva: lo que colorea ya no lo colorea ninguna regla de después"), f.interruptor(enlace(\.exclusive, false)),
                   id: "Regla_Exclusiva"),
        ], pie: L("Sintaxis de ChromaTerm/Python: (?i) sin distinguir mayúsculas, \\b borde de palabra, (…) grupos."))
    }

    // MARK: - los colores de cada grupo

    /// Lo que obliga a rehacer las filas: marcar negrita o cursiva, no.
    private struct Filas: Equatable {
        struct Una: Equatable {
            let id: HighlightRuleDraft.Row.ID
            let grupo: Int
            let texto: String?
            let fondo: String?
        }
        let filas: [Una]
        let grupos: Int
    }

    private func colores() {
        let e = f.e
        let anadir = e.boton(L("Añadir color para un grupo"), id: "Regla_AnadirColor") { [weak self] in
            self?.borrador.addRow()
            self?.pintar()
        }
        anadir.horizontalAlignment = .left
        let filas = f.lista({ [weak self] in
            Filas(filas: (self?.borrador.rows ?? []).map { .init(id: $0.id, grupo: $0.group, texto: $0.style.foreground, fondo: $0.style.background) },
                  grupos: self?.ahora?.groupCount ?? 0)
        }) { [weak self] d in
            guard let self else { return [] }
            return borrador.rows.enumerated().map { self.fila($0, $1, grupos: d.grupos) }
        }
        f.apartado(L("Colores"), [filas, anadir],
                   pie: L("Grupo 0 = todo el acierto. Los colores con nombre siguen al tema (si está activado «Con los colores del tema»)."))
        (filas.parent as? Border)?.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
    }

    private func cambiar(_ id: HighlightRuleDraft.Row.ID, _ cambio: (inout HighlightRuleDraft.Row) -> Void) {
        guard let i = borrador.rows.firstIndex(where: { $0.id == id }) else { return }
        cambio(&borrador.rows[i])
        pintar()
    }

    private func fila(_ i: Int, _ r: HighlightRuleDraft.Row, grupos: Int) -> FrameworkElement {
        let e = f.e, id = r.id
        let grupo = Desplegable(e, HighlightRule.groupChoices(groupCount: grupos, current: r.group).map { ("\($0.group)", $0.label) },
                                "\(r.group)", nombre: L("Grupo"), id: "Regla_Grupo_\(i)") { [weak self] elegido in
            if let n = Int(elegido) { self?.cambiar(id) { $0.group = n } }
        }
        func casilla(_ letra: String, _ ayuda: String, _ campo: WritableKeyPath<HighlightStyle, Bool>) -> CheckBox {
            let c = e.casilla(letra, r.style[keyPath: campo], id: "Regla_\(letra)_\(i)") { [weak self] si in
                self?.cambiar(id) { $0.style[keyPath: campo] = si }
            }
            AutomationProperties.setName(c, ayuda)
            ToolTipService.setToolTip(c, ayuda)
            return c
        }
        let quitar = e.botonSuelto(Glifo.quitar, L("Quitar este color"), id: "Regla_Quitar_\(i)") { [weak self] in
            self?.borrador.rows.removeAll { $0.id == id }
            self?.pintar()
        }
        let piezas = [e.parrafo(L("Grupo")), grupo.boton]
            + color(i, id, L("Texto"), "Texto", \.foreground, r.style) + color(i, id, L("Fondo"), "Fondo", \.background, r.style)
            + [casilla("B", L("Negrita"), \.bold), casilla("I", L("Cursiva"), \.italic), casilla("U", L("Subrayado"), \.underline)]
        return PiezasExplorador.enFila([(.star, [e.enLinea(piezas, separacion: 7)]), (.auto, [quitar])])
    }

    /// Los colores con nombre (los del tema) en un menú y, al lado, uno a mano («#rrggbb»).
    private func color(_ i: Int, _ id: HighlightRuleDraft.Row.ID, _ titulo: String, _ clave: String,
                       _ campo: WritableKeyPath<HighlightStyle, String?>, _ estilo: HighlightStyle) -> [FrameworkElement] {
        let e = f.e, valor = estilo[keyPath: campo], visto = HighlightStyle.color(valor, palette: paleta), paleta = paleta
        let poner: (String?) -> Void = { [weak self] nuevo in self?.cambiar(id) { $0.style[keyPath: campo] = nuevo } }
        let cuadro = Border()
        cuadro.width = 12
        cuadro.height = 12
        cuadro.cornerRadius = EstiloMac.radio(2)
        cuadro.background = visto.map { EstiloMac.pincel($0) } ?? e.transparente
        cuadro.borderBrush = e.apagado
        cuadro.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        let corto = EstiloMac.letra(HighlightStyle.shortName(valor, palette: paleta), tamano: 10, color: e.texto)
        corto.fontFamily = EstiloMac.fuenteMono
        corto.maxWidth = 60
        corto.textTrimming = .characterEllipsis
        let menu = Button(), dicho = valor.map { "\(titulo): \(HighlightStyle.fullName($0, palette: paleta))" } ?? titulo
        e.vestir(menu)
        menu.padding = Thickness(left: 6, top: 2, right: 6, bottom: 2)
        menu.content = e.enLinea([cuadro, corto], separacion: 4)
        AutomationProperties.setName(menu, dicho)
        AutomationProperties.setAutomationId(menu, "Regla_\(clave)_\(i)")
        ToolTipService.setToolTip(menu, dicho)
        menu.flyout = MenuTema.alAbrir {
            // (el color que se ve con este tema y, detrás, el hueco que se guarda en la regla: «rosa  f.cyan»)
            [.orden(L("Ninguno")) { poner(nil) }, .separador] + HighlightStyle.colorNames.map { n in
                .color(paleta[n]?.nombre ?? n, detalle: "f.\(n)", paleta[n].map { EstiloMac.pincel($0) } ?? e.transparente) { poner(n) }
            }
        }
        let otro = e.muestra(visto ?? RGB(128, 128, 128), ayuda: L("\(titulo): otro color (#rrggbb)"), ancho: 24) { [weak self] in
            self?.app.elegirColor(visto ?? RGB(128, 128, 128)) { if let nuevo = $0 { poner(nuevo.description) } }
        }
        return [menu, otro]
    }

    // MARK: - la vista previa

    private func muestra() {
        let e = f.e
        let caja = MuestraResaltado.vista("", ajustes: app.settings, estilo: e, con: nil, paleta: [:])
        caja.padding = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        caja.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        let cuenta = f.nota { [weak self] in
            guard let self, let bloque = caja.child as? TextBlock else { return nil }
            let h = ahora.map { Highlighter(rules: [$0], palette: self.paleta) }
            MuestraResaltado.pintar(bloque, borrador.sample, con: h, paleta: paleta)
            return h.map { L("Colorea \(HighlightSample.coloredLines(self.borrador.sample, with: $0)) líneas de la muestra") }
        }
        let texto = f.editor(enlace(\.sample, ""), id: "Regla_Muestra", alto: 90)
        texto.height = 90
        f.apartado(L("Vista previa (sólo esta regla)"), [texto, caja, cuenta])
    }
}
