import NetDeckCore
import WinUI

/// El armazón de las hojas del Mac con una lista y lo elegido (`TunnelSheet`, `MacroSheet`): a la izquierda, el título, la
/// lista y su barra de iconos; a la derecha, `detalle`; abajo, el mensaje (o la ruta del archivo) y los botones. Se monta
/// de nuevo cada vez que se abre, con el tema de entonces. // no verificado en Windows
final class HojaConLista {
    let view = ScrollViewer()
    /// Donde se desplaza la lista: lo que queda fuera no se puede pulsar ni arrastrar.
    private(set) var lista = ScrollViewer()
    private var filas = FilasDeLista()
    private var estilo = EstiloMac.actual
    private var cuenta = TextBlock()
    private var sinGuardar = TextBlock()
    private var mensaje = TextBlock()
    private var ruta = ""
    var arrastrables: [(vista: FrameworkElement, clave: AnyHashable)] { view.visibility == .visible ? filas.arrastrables : [] }

    init() {
        view.verticalScrollBarVisibility = .disabled
        view.verticalScrollMode = .disabled
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
    }

    /// `id`: el del mensaje de abajo.
    func montar(_ e: EstiloMac, titulo: String, ancho: Double, filtro: FrameworkElement? = nil, barra: FrameworkElement,
                detalle: FrameworkElement, pie: [FrameworkElement], ruta: String, id: String) {
        estilo = e
        self.ruta = ruta
        let nombre = EstiloMac.letra(titulo, tamano: 13, peso: 800, color: e.acento)
        nombre.characterSpacing = e.espaciado(13, 3)
        cuenta = EstiloMac.letra("", tamano: 10, color: e.apagado)
        cuenta.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0)
        sinGuardar = EstiloMac.letra(L("● sin guardar"), tamano: 10, peso: 700, color: e.aviso)
        let cabecera = PiezasExplorador.enFila([(.auto, [nombre]), (.star, [cuenta]), (.auto, [sinGuardar])])
        cabecera.margin = Thickness(left: 12, top: 14, right: 12, bottom: filtro == nil ? 8 : 0)
        filtro?.margin = Thickness(left: 10, top: 10, right: 10, bottom: 10)
        filas = FilasDeLista()
        filas.panel.margin = Thickness(left: 8, top: 0, right: 8, bottom: 0)
        barra.margin = Thickness(left: 8, top: 8, right: 8, bottom: 8)
        lista = Self.conScroll(filas.panel)
        let columna = Self.enColumna([(cabecera, false)] + (filtro.map { [($0, false)] } ?? [])
                                     + [(lista, true), (e.raya(), false), (barra, false)])
        columna.background = e.barra
        columna.width = ancho
        let arriba = PiezasExplorador.enFila([(.auto, [columna]), (.auto, [e.raya(vertical: true)]), (.star, [detalle])])

        mensaje = e.parrafo("", tamano: 11, apagado: true)
        mensaje.maxLines = 2
        mensaje.textTrimming = .characterEllipsis
        mensaje.verticalAlignment = .center
        AutomationProperties.setAutomationId(mensaje, id)
        let abajo = PiezasExplorador.enFila([(.star, [mensaje]), (.auto, [e.enLinea(pie, separacion: 10)])])
        abajo.columnSpacing = 10
        abajo.padding = Thickness(left: 16, top: 0, right: 16, bottom: 0)
        abajo.height = 56
        abajo.background = e.barra
        view.content = Self.enColumna([(arriba, true), (e.raya(), false), (abajo, false)])
        decir("")
    }

    func contar(_ n: Int, sinGuardar pendiente: Bool) {
        cuenta.text = "\(n)"
        sinGuardar.visibility = pendiente ? .visible : .collapsed
    }

    /// El mensaje de abajo; vacío, la ruta del archivo. `problema`: lo que no deja guardar, con su ⚠.
    func decir(_ texto: String, problema: Bool = false) {
        mensaje.text = ""
        if problema {
            let aviso = Run()
            aviso.fontFamily = EstiloMac.fuenteIconos
            aviso.text = Glifo.aviso + "  "
            mensaje.inlines.append(aviso)
        }
        let dicho = Run()
        dicho.text = texto.isEmpty ? ruta : texto
        mensaje.inlines.append(dicho)
        mensaje.foreground = problema || texto.hasPrefix("✗") ? estilo.mal : estilo.apagado
    }

    // MARK: - lista

    typealias Parte = FilasDeLista.Parte
    typealias Fila = FilasDeLista.Fila

    func listar(_ partes: [Parte]) { filas.listar(partes) }

    /// Un panel vertical en el que `true` es la parte que se queda con el alto que sobra.
    static func enColumna(_ partes: [(FrameworkElement, Bool)], separacion: Double = 0) -> Grid {
        let g = Grid()
        g.rowSpacing = separacion
        for (i, (parte, crece)) in partes.enumerated() {
            let r = RowDefinition()
            r.height = GridLength(value: 1, gridUnitType: crece ? .star : .auto)
            g.rowDefinitions.append(r)
            Grid.setRow(parte, Int32(i))
            g.children.append(parte)
        }
        return g
    }

    static func conScroll(_ contenido: FrameworkElement) -> ScrollViewer {
        let s = ScrollViewer()
        s.verticalScrollBarVisibility = .auto
        s.horizontalScrollBarVisibility = .disabled
        s.content = contenido
        return s
    }
}

/// Las filas de una lista. Con las mismas claves y en el mismo orden, los controles son los que hay: al elegir una o al
/// escribir no se pierden ni el clic (WinUI lo da al soltar, si el botón sigue siendo el mismo) ni el foco.
final class FilasDeLista {
    /// La clave lleva lo que obliga a hacer la fila de nuevo; lo demás se repinta. `dato`: lo suyo, si se puede arrastrar.
    enum Parte {
        case fila(clave: String, dato: AnyHashable? = nil, String, String = "", elegida: Bool, () -> Fila)
        case otra(clave: String, dato: AnyHashable? = nil, () -> FrameworkElement)

        var clave: String {
            switch self {
            case .fila(let clave, _, _, _, _, _), .otra(let clave, _, _): clave
            }
        }
    }

    let panel = StackPanel()
    /// Las que se ordenan arrastrando, con lo suyo.
    private(set) var arrastrables: [(vista: FrameworkElement, clave: AnyHashable)] = []
    private var claves: [String] = []
    private var pintadas: [Fila?] = []

    init() { panel.spacing = 1 }

    func listar(_ partes: [Parte]) {
        let nuevas = partes.map(\.clave)
        if nuevas != claves {
            claves = nuevas
            panel.children.clear()
            arrastrables = []
            pintadas = partes.map { parte in
                let vista: FrameworkElement, suyo: AnyHashable?, fila: Fila?
                switch parte {
                case .fila(_, let dato, _, _, _, let hacer):
                    let nueva = hacer()
                    (vista, suyo, fila) = (nueva.vista, dato, nueva)
                case .otra(_, let dato, let hacer): (vista, suyo, fila) = (hacer(), dato, nil)
                }
                panel.children.append(vista)
                if let suyo { arrastrables.append((vista, suyo)) }
                return fila
            }
        }
        for case (.fila(_, _, let titulo, let detalle, let elegida, _), let fila?) in zip(partes, pintadas) {
            fila.pintar(titulo, detalle, elegida: elegida)
        }
    }

    /// Una fila: su icono (o lo que lleve delante), el nombre, el detalle y, si lo lleva, algo detrás.
    final class Fila {
        let vista: Grid
        let boton = Button()
        private let e = EstiloMac.actual
        private let deSistema: Bool
        private var pintada: (String, String, Bool)?
        private let titulo: TextBlock
        private let detalle = EstiloMac.letra("", tamano: 9.5)
        private let icono: TextBlock?
        private let logo: WinUI.Path?
        private let conColor: [(letra: TextBlock, color: Brush?)]

        /// `deSistema`: como la `List` de macOS (el editor de botones): sin negrita, con una raya entre filas y la elegida en gris.
        /// `conColor`: lo de `detras` o `debajo` que tiene color propio; en la fila elegida, el del nombre, que es el que se lee.
        init(_ glifo: String? = nil, logo: SessionLogo? = nil, delante: FrameworkElement? = nil, junto: FrameworkElement? = nil, detras: FrameworkElement? = nil,
             debajo: FrameworkElement? = nil, conColor: [TextBlock] = [], deSistema: Bool = false, id: String, _ pulsar: @escaping () -> Void) {
            self.deSistema = deSistema
            self.conColor = conColor.map { ($0, $0.foreground) }
            titulo = EstiloMac.letra("", tamano: deSistema ? 13 : 12, peso: deSistema ? 400 : 600)
            icono = glifo.map { EstiloMac.icono($0, tamano: 10) }
            icono?.width = 16
            icono?.textAlignment = .center
            let dibujo = logo.map { LogoSesion.vista($0, lado: 12, ancho: 16, pincel: EstiloMac.actual.acento2) }
            self.logo = dibujo
            // (sólo llega uno de los tres)
            let textos = StackPanel(), alPrincipio = [icono as FrameworkElement?, dibujo, delante].compactMap { $0 }
            textos.spacing = 1
            textos.verticalAlignment = .center
            textos.margin = Thickness(left: alPrincipio.isEmpty ? 0 : 8, top: 0, right: 0, bottom: 0)
            detalle.opacity = 0.7
            if let junto { textos.children.append(e.enLinea([titulo, junto])) } else { textos.children.append(titulo) }
            textos.children.append(detalle)
            if let debajo { textos.children.append(debajo) }
            e.plano(boton, fijo: e.transparente)                    // (el color lo pone la fila, con lo que lleve detrás)
            boton.content = PiezasExplorador.enFila([(.auto, alPrincipio), (.star, [textos])])
            boton.padding = Thickness(left: 7, top: deSistema ? 0 : 5, right: 7, bottom: deSistema ? 0 : 5)
            if deSistema { boton.height = 23 }
            AutomationProperties.setAutomationId(boton, id)
            detras?.margin = Thickness(left: 0, top: 0, right: 7, bottom: 0)
            detras?.verticalAlignment = .center
            vista = PiezasExplorador.enFila([(.star, [boton]), (.auto, detras.map { [$0] } ?? [])])
            vista.borderBrush = EstiloMac.pincel(e.tema.text, alfa: 0.12)
            boton.click.addHandler { _, _ in pulsar() }
        }

        func pintar(_ nombre: String, _ texto: String, elegida: Bool) {
            if let pintada, pintada == (nombre, texto, elegida) { return }
            pintada = (nombre, texto, elegida)
            titulo.text = nombre
            detalle.text = texto
            detalle.visibility = texto.isEmpty ? .collapsed : .visible
            let color = elegida && !deSistema ? e.sobrePestana : e.texto
            for letra in [titulo, detalle] { letra.foreground = color }
            for (letra, suyo) in conColor { letra.foreground = elegida && !deSistema ? color : suyo }
            icono?.foreground = elegida ? e.sobrePestana : e.acento2
            logo?.fill = elegida ? e.sobrePestana : e.acento2
            let encendida = deSistema ? EstiloMac.pincel(e.tema.text, alfa: 0.28) : e.pestana
            vista.background = elegida ? encendida : e.transparente
            vista.cornerRadius = EstiloMac.radio(deSistema && !elegida ? 0 : 6)
            vista.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: deSistema && !elegida ? 1 : 0)
            AutomationProperties.setName(boton, nombre)
            AutomationProperties.setItemStatus(boton, elegida ? L("elegido") : "")
        }
    }
}
