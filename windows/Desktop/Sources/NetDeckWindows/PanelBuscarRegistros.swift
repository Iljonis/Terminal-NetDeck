import Foundation
import NetDeckCore
import WinUI

/// Buscar en TODOS los registros, la hoja `LogSearchSheet` del Mac (940 × 600). Lo que pasa en ella está en `LogFinder`
/// (núcleo): aquí sólo se pinta. // no verificado en Windows
@MainActor
final class PanelBuscarRegistros {
    let view = ScrollViewer()

    private unowned let app: NetDeckWindows
    private var finder = LogFinder(folder: URL(fileURLWithPath: "."))
    private lazy var pintor = Pintor { [weak self] in self?.pintar() }
    private lazy var pintorContexto = Pintor { [weak self] in self?.pintarContexto() }
    // (se hacen de nuevo cada vez que se abre, con el tema de entonces)
    private var e = EstiloMac.actual
    private var alPintar: [() -> Void] = []
    private var campo = CampoBuscar("", id: "")
    private var lista = StackPanel()
    private var visorLista = ScrollViewer()
    private var contexto = StackPanel()
    private var pintados: [LogHit] = []
    private var filas: [LogHit.ID: Button] = [:]
    private var elegida: Button?
    private var partes = Grid()

    init(_ app: NetDeckWindows) {
        self.app = app
        view.verticalScrollBarVisibility = .disabled
        view.verticalScrollMode = .disabled
        view.horizontalScrollBarVisibility = .disabled
    }

    func mostrar() {
        finder.stop()
        finder = LogFinder(folder: app.settings.urlRegistro)
        finder.onHits = { [weak self] in _ = try? self?.visorLista.focus(.programmatic) }
        montar()
        pintor.ya()
        pintorContexto.ya()
        Task { [finder] in await finder.loadHosts() }
    }

    func cerrar() {
        finder.stop()
        app.showPanel(nil)
    }

    /// Busca `texto` sin teclearlo (la demo).
    func buscarTexto(_ texto: String) {
        campo.caja.text = texto
        finder.query = texto
        finder.search()
    }

    // MARK: - piezas

    private func montar() {
        e = EstiloMac.actual
        (alPintar, pintados, filas, elegida) = ([], [], [:], nil)
        let finder = finder

        campo = CampoBuscar(L("IP, MAC (cualquier formato), interfaz, texto…"), id: "BuscarRegistros_Consulta")
        campo.vestir(e)
        campo.caja.textChanged.addHandler { origen, _ in finder.query = (origen as? TextBox)?.text ?? "" }
        campo.caja.previewKeyDown.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            switch args.key.rawValue {
            case 13: finder.search()
            case 40: _ = try? visorLista.focus(.keyboard)
            default: return
            }
            args.handled = true
        }
        let buscar = e.boton(L("Buscar"), id: "BuscarRegistros_Buscar") { finder.search() }
        let espera = EstiloMac.icono(Glifo.espera, tamano: 14, color: e.acento)
        espera.verticalAlignment = .center
        alPintar.append { espera.visibility = finder.searching ? .visible : .collapsed }
        let arriba = PiezasExplorador.enFila([(.star, [campo.view]), (.auto, [e.enLinea([buscar, espera])])])
        arriba.columnSpacing = 8

        let lineas = [0, 1].map { n in
            let t = EstiloMac.letra("", tamano: 10)
            t.textTrimming = .characterEllipsis
            alPintar.append { [e] in
                let estado = finder.status
                t.visibility = n < estado.count ? .visible : .collapsed
                guard n < estado.count else { return }
                t.text = estado[n].text
                switch estado[n].tone {
                case .quiet: t.foreground = e.apagado
                case .warning: t.foreground = e.aviso
                case .failure: t.foreground = EstiloMac.pincel(e.tema.bad)
                }
            }
            return t
        }
        let estado = StackPanel()
        estado.spacing = 2
        for t in lineas { estado.children.append(t) }

        let hoja = HojaConLista.enColumna([(arriba, false), (opciones(), false), (estado, false), (paneles(), true), (pie(), false)],
                                          separacion: 10)
        hoja.padding = Thickness(left: 16, top: 16, right: 16, bottom: 16)
        view.content = hoja
    }

    /// Las opciones como botones, el equipo y el periodo.
    private func opciones() -> StackPanel {
        let finder = finder
        let equipo = Desplegable(e, finder.hostOptions, finder.host, nombre: L("Equipo"), id: "BuscarRegistros_Equipo") { finder.host = $0 }
        alPintar.append { equipo.opciones = finder.hostOptions }
        let periodos = LogFinder.periodOptions
        let periodo = Desplegable(e, Desplegable.conClave(periodos), "\(finder.period)", nombre: L("Periodo"),
                                  id: "BuscarRegistros_Periodo") { elegido in
            if let p = periodos.first(where: { "\($0.value)" == elegido }) { finder.period = p.value }
        }
        let filaEquipo = e.fila(L("Equipo"), equipo.boton), filaPeriodo = e.fila(L("Periodo"), periodo.boton)
        filaEquipo.width = 260
        filaEquipo.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0)
        filaPeriodo.width = 220
        return e.enLinea([
            opcion(L("Regex"), L("Interpretar como expresión regular"), "Regex", \.isRegex),
            opcion(L("Mayúsculas"), L("Distinguir mayúsculas de minúsculas"), "Mayusculas", \.caseSensitive),
            opcion(L("Palabra"), L("Sólo palabras completas"), "Palabra", \.wholeWord), filaEquipo, filaPeriodo
        ], separacion: 10)
    }

    private func opcion(_ titulo: String, _ ayuda: String, _ id: String, _ valor: ReferenceWritableKeyPath<LogFinder, Bool>) -> Button {
        let finder = finder
        let b = e.boton(titulo, id: "BuscarRegistros_" + id) { finder[keyPath: valor].toggle() }
        ToolTipService.setToolTip(b, ayuda)
        alPintar.append { [e] in e.encender(b, finder[keyPath: valor]) }
        return b
    }

    /// La lista y el contexto, con la separación que se arrastra (`HSplitView`).
    private func paneles() -> Grid {
        lista = StackPanel()
        visorLista = HojaConLista.conScroll(lista)
        visorLista.isTabStop = true
        AutomationProperties.setAutomationId(visorLista, "BuscarRegistros_Lista")
        AutomationProperties.setName(visorLista, L("Resultados"))
        let finder = finder
        visorLista.previewKeyDown.addHandler { [weak self] _, args in
            guard let args else { return }
            switch args.key.rawValue {
            case 38: finder.move(-1)
            case 40: finder.move(1)
            case 13:
                guard let hit = finder.current else { return }
                self?.app.abrirRuta(hit.file)
            default: return
            }
            args.handled = true
        }
        contexto = StackPanel()
        contexto.padding = Thickness(left: 8, top: 8, right: 8, bottom: 8)

        let g = Grid(), asa = Border(), columnas = [ColumnDefinition(), ColumnDefinition(), ColumnDefinition()]
        for (c, ancho) in zip(columnas, [1.2, 0, 1]) {
            c.width = ancho == 0 ? GridLength(value: 9, gridUnitType: .pixel) : GridLength(value: ancho, gridUnitType: .star)
            g.columnDefinitions.append(c)
        }
        let cajaLista = Border()
        cajaLista.child = visorLista
        cajaLista.background = e.panel(alfa: 0.5)
        cajaLista.cornerRadius = EstiloMac.radio(6)
        asa.child = e.raya(vertical: true)
        asa.background = e.transparente                             // (sin fondo no le llega el ratón)
        for (i, pieza) in [cajaLista as FrameworkElement, asa, HojaConLista.conScroll(contexto)].enumerated() {
            Grid.setColumn(pieza, Int32(i))
            g.children.append(pieza)
        }
        partes = g
        var arrastrando = false
        asa.pointerPressed.addHandler { [weak self] origen, args in
            guard let g = self?.partes, let args, let p = try? args.getCurrentPoint(g), p.properties.isLeftButtonPressed else { return }
            arrastrando = (try? (origen as? Border)?.capturePointer(args.pointer)) == true
            args.handled = true
        }
        asa.pointerMoved.addHandler { [weak self] _, args in
            guard arrastrando, let g = self?.partes, let args, let p = try? args.getCurrentPoint(g) else { return }
            let ancho = g.actualWidth - 9, izquierda = max(360, min(Double(p.position.x), ancho - 300))
            columnas[0].width = GridLength(value: izquierda, gridUnitType: .star)
            columnas[2].width = GridLength(value: ancho - izquierda, gridUnitType: .star)
            args.handled = true
        }
        asa.pointerReleased.addHandler { origen, args in
            arrastrando = false
            if let args { try? (origen as? Border)?.releasePointerCapture(args.pointer) }
        }
        asa.pointerCaptureLost.addHandler { _, _ in arrastrando = false }
        return g
    }

    private func pie() -> Grid {
        let finder = finder
        func boton(_ titulo: String, _ id: String, _ accion: @escaping (LogHit) -> Void) -> Button {
            e.boton(titulo, id: "BuscarRegistros_" + id) { if let hit = finder.current { accion(hit) } }
        }
        let suyos = e.enLinea([
            boton(L("Abrir el registro"), "Abrir") { [app] in app.abrirRuta($0.file) },
            boton(L("Mostrar en el Explorador"), "Mostrar") { [app] in app.mostrarEnExplorador($0.file) },
            boton(L("Copiar línea"), "CopiarLinea") { VistaTerminal.escribirPortapapeles($0.text) },
            boton(L("Copiar ruta"), "CopiarRuta") { VistaTerminal.escribirPortapapeles(ArchivosExplorador.ruta($0.file)) }
        ])
        alPintar.append { suyos.visibility = finder.current == nil ? .collapsed : .visible }
        return e.pie([suyos], [e.boton(L("Cerrar"), id: "BuscarRegistros_Cerrar") { [weak self] in self?.cerrar() }])
    }

    // MARK: - pintar

    private func pintar() {
        for pintor in alPintar { pintor() }
        if finder.hits != pintados {
            pintados = finder.hits
            (filas, elegida) = ([:], nil)
            lista.children.clear()
            for hit in pintados {
                let b = fila(hit)
                filas[hit.id] = b
                lista.children.append(b)
            }
        }
        let ahora = finder.selected.flatMap { filas[$0] }
        guard ahora !== elegida else { return }
        if let elegida { marcar(elegida, false) }
        if let ahora {
            marcar(ahora, true)
            try? ahora.startBringIntoView()
        }
        elegida = ahora
    }

    /// La línea, con los aciertos marcados, y de dónde sale.
    private func fila(_ hit: LogHit) -> Button {
        let vista = hit.preview(), b = Button(), textos = StackPanel()
        let linea = mono(vista.text, vista.ranges)
        linea.textTrimming = .characterEllipsis
        textos.spacing = 2
        textos.children.append(linea)
        textos.children.append(EstiloMac.letra(hit.place, tamano: 10, color: e.apagado))
        b.content = textos
        b.padding = Thickness(left: 8, top: 4, right: 8, bottom: 4)
        b.borderBrush = EstiloMac.pincel(e.tema.text, alfa: 0.12)
        b.isTabStop = false                                         // (se recorre con las flechas, desde la lista)
        marcar(b, false)
        AutomationProperties.setName(b, "\(vista.text), \(hit.place)")
        b.click.addHandler { [weak self] _, _ in
            self?.finder.selected = hit.id
            _ = try? self?.visorLista.focus(.programmatic)
        }
        return b
    }

    private func marcar(_ b: Button, _ si: Bool) {
        e.plano(b, fijo: si ? EstiloMac.pincel(e.tema.text, alfa: 0.28) : e.transparente)
        b.cornerRadius = EstiloMac.radio(si ? 6 : 0)
        b.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: si ? 0 : 1)
        AutomationProperties.setItemStatus(b, si ? L("elegido") : "")
    }

    private func pintarContexto() {
        let lineas = finder.context, comparador = finder.matcher
        contexto.children.clear()
        for l in lineas {
            let numero = mono(String(l.number), [])
            let texto = mono(l.text.isEmpty ? " " : l.text, comparador?.ranges(in: l.text) ?? [], color: l.isHit ? e.acento : nil)
            numero.width = 40
            numero.textAlignment = .right
            numero.foreground = EstiloMac.pincel(e.tema.text, alfa: 0.35)
            texto.textWrapping = .wrap
            texto.isTextSelectionEnabled = true
            if l.isHit { texto.fontWeight = .init(weight: 600) }
            let fila = PiezasExplorador.enFila([(.auto, [numero]), (.star, [texto])])
            fila.columnSpacing = 8
            contexto.children.append(fila)
        }
    }

    /// Un `Run` no tiene fondo: lo que acierta se marca con un `TextHighlighter`, que cuenta en UTF-16 y, si no se le dice
    /// el color de la letra, la pinta en negro.
    private func mono(_ texto: String, _ rangos: [Range<Int>], color: SolidColorBrush? = nil) -> TextBlock {
        let t = EstiloMac.letra(texto, tamano: 10, color: color ?? e.texto), marca = TextHighlighter()
        t.fontFamily = EstiloMac.fuenteMono
        guard !rangos.isEmpty else { return t }
        marca.background = e.acento(alfa: 0.35)
        marca.foreground = color ?? e.texto
        var donde = 0
        for trozo in LogSegment.split(texto, ranges: rangos) {
            let largo = trozo.text.utf16.count
            if trozo.isMatch { marca.ranges.append(WinUI.TextRange(startIndex: Int32(donde), length: Int32(largo))) }
            donde += largo
        }
        t.textHighlighters.append(marca)
        return t
    }
}

extension EstiloMac {
    /// Un botón que se queda encendido (`Toggle` con `.toggleStyle(.button)`): relleno y borde de acento.
    func encender(_ b: Button, _ si: Bool) {
        vestir(b)
        if si {
            let fondo = acento(alfa: 0.25)
            b.background = fondo
            b.borderBrush = acento
            Self.conservarColores(b, encima: fondo, pulsado: fondo, borde: acento)
        }
        AutomationProperties.setItemStatus(b, si ? L("elegido") : "")
    }
}
