import NetDeckCore
import UWP
import struct WindowsFoundation.Point
import WinUI

/// Un menú con el panel del Mac (`ThemedMenuPanel`): los del clic derecho, los que cuelgan de un botón y los de la barra.
/// No son `MenuFlyout`: WinUI los pinta fuera del marco, sin los colores del tema, y salían grises en todos.
/// Se rellena cada vez que se abre (lo que se puede hacer cambia) y se vacía al cerrarse.
final class MenuTema {
    enum Entrada {
        case orden(String, String? = nil, logo: SessionLogo? = nil, tecla: String? = nil, activa: Bool = true, peligro: Bool = false,
                   tinte: SolidColorBrush? = nil, ayuda: String? = nil, id: String? = nil, () -> Void)
        /// Una opción de un desplegable, con la marca en la elegida (al abrirlo, encendida y a la vista).
        case opcion(String, elegida: Bool, () -> Void)
        /// Un color de la paleta: su muestra, el nombre y, apagado, el hueco que se guarda.
        case color(String, detalle: String, SolidColorBrush, () -> Void)
        case titulo(String)
        case nota(String)
        case submenu(String, String? = nil, activa: Bool = true, con: [Entrada])
        /// Una carpeta de «Grupos» (menú «+»): con el ratón encima, lo suyo en un panel al lado; al pulsarla, la acción.
        case carpeta(String, cuantas: Int, sangria: Int, ayuda: String, con: () -> [Entrada], () -> Void)
        /// Sus filas se desplazan dentro del menú cuando son más de `maximo`.
        case lista([Entrada], maximo: Double)
        case separador
    }

    private struct Fila {
        let boton: Button
        let barra: Grid
        let nombre: TextBlock
        let icono: TextBlock?
        let logo: WinUI.Path?
        let colorIcono: SolidColorBrush
        let color: SolidColorBrush
        /// Cuánto se ve el acento con la fila encendida: menos en la cabecera de un submenú, como en el Mac.
        let velo: Double
        /// Los submenús en los que está (con alguno plegado, no cuenta para las flechas); nil: sólo va con el ratón.
        let grupos: [StackPanel]?
        let pulsar: () -> Void
    }

    /// El relleno que `FlyoutPresenter` deja alrededor (`FlyoutContentThemePadding`): el panel lo cubre con sus márgenes,
    /// que desde Swift no se puede poner un `Thickness` en un estilo.
    static let cubreMarco = Thickness(left: -16, top: -15, right: -16, bottom: -17)

    private let flyout: Flyout
    private let estilo: EstiloMac
    /// El menú «+» del Mac (`NewMenu`) lleva las filas un poco más altas que los demás (`ThemedMenuPanel`).
    private let amplio: Bool
    private var alto: Double { amplio ? 26 : 25 }
    private var filas: [Fila] = []
    private var encendida: Int?
    private var marcada: Int?
    private var elegida: (() -> Void)?
    /// El panel de al lado de una carpeta, cuántas filas son del menú (las demás son suyas) y el turno del ratón.
    private let lateral = StackPanel()
    private var propias = 0
    private var turno = 0

    private init(_ flyout: Flyout, _ estilo: EstiloMac, amplio: Bool) {
        self.flyout = flyout
        self.estilo = estilo
        self.amplio = amplio
    }

    /// `entradas` se pide al abrirlo. El menú es el `sender` de sus eventos: su objeto Swift no lo guarda nadie más.
    /// `alLado`: el de la izquierda (-1) o el de la derecha (1), en la barra de menús.
    static func alAbrir(ancho: Double = 210, hacia lado: FlyoutPlacementMode = .bottomEdgeAlignedLeft, amplio: Bool = false,
                        alLado: ((Int) -> Void)? = nil, alCerrar: (() -> Void)? = nil,
                        _ entradas: @escaping () -> [Entrada]) -> Flyout {
        let flyout = Flyout()
        flyout.placement = lado
        flyout.shouldConstrainToRootBounds = false               // (como un menú: puede salirse de la ventana)
        var abierto: MenuTema?
        var globos: [(DependencyObject, Any)] = []
        flyout.opening.addHandler { sender, _ in
            guard let flyout = sender as? Flyout else { return }
            if let elemento = flyout.target { globos += quitarGlobos(de: elemento) }
            let menu = MenuTema(flyout, .actual, amplio: amplio)
            abierto = menu
            vestir(flyout, menu.estilo, alto: amplio ? 800 : 520)
            flyout.content = menu.contenido(entradas(), ancho: ancho, alLado: alLado)
        }
        // (WinUI no da el teclado a un `Flyout` abierto con el ratón desde un botón sin foco, como los `BotonNeon`: ni Esc ni
        // las flechas iban al menú, y el clic siguiente sólo lo cerraba. Sin marca, la fila con el foco no se resalta)
        flyout.opened.addHandler { _, _ in
            guard let abierto else { return }
            if let marcada = abierto.marcada { abierto.encender(marcada) }
            guard let fila = abierto.marcada ?? abierto.alcanzables.first else { return }
            _ = try? abierto.filas[fila].boton.focus(.keyboard)
        }
        // (la acción, con el menú ya cerrado, como en el Mac: antes, el foco volvía después a donde estaba)
        flyout.closed.addHandler { sender, _ in
            (sender as? Flyout)?.content = nil
            // (si entretanto han puesto otro, como la pestaña al cambiar de estado, vale el nuevo)
            for (elemento, globo) in globos where ToolTipService.getToolTip(elemento) == nil {
                ToolTipService.setToolTip(elemento, globo)
            }
            globos = []
            let accion = abierto?.elegida
            abierto = nil
            alCerrar?()
            accion?()
        }
        return flyout
    }

    /// Los globos de ayuda de `elemento` y de lo que lleva dentro, quitados mientras su menú está abierto: WinUI sacaba el
    /// suyo encima del menú al pasar de uno a otro. (Lo que tiene menú propio, como las filas de una lista, no cuenta)
    private static func quitarGlobos(de elemento: DependencyObject) -> [(DependencyObject, Any)] {
        var quitados: [(DependencyObject, Any)] = []
        if let globo = ToolTipService.getToolTip(elemento) {
            quitados.append((elemento, globo))
            ToolTipService.setToolTip(elemento, nil)
        }
        let hijos = VisualTreeHelper.getChildrenCount(elemento)
        guard hijos > 0 else { return quitados }
        for i in 0..<hijos {
            guard let hijo = VisualTreeHelper.getChild(elemento, i), (hijo as? UIElement)?.contextFlyout == nil else { continue }
            quitados += quitarGlobos(de: hijo)
        }
        return quitados
    }

    /// El del clic derecho en un sitio de `elemento` (el terminal, que no cuelga de un botón).
    static func mostrar(_ entradas: [Entrada], en elemento: UIElement, _ punto: Point) {
        let opciones = FlyoutShowOptions()
        opciones.position = punto
        // (el teclado vuelve a `elemento` antes de la acción, que puede llevárselo: WinUI se lo daba al primer botón de la ventana)
        try? alAbrir(alCerrar: { _ = try? elemento.focus(.programmatic) }, { entradas }).showAt(elemento, opciones)
    }

    /// El marco de un `Flyout` con el fondo y el borde del tema (los del Mac: la barra, opaca).
    static func vestir(_ flyout: Flyout, _ estilo: EstiloMac, alto: Double = 520) {
        let marco = Style(TypeName(name: "Microsoft.UI.Xaml.Controls.FlyoutPresenter", kind: .metadata))
        marco.setters.append(Setter(Control.backgroundProperty, estilo.barra))
        marco.setters.append(Setter(Control.borderBrushProperty, estilo.linea))
        for (medida, valor) in [(FrameworkElement.minWidthProperty, 0.0), (FrameworkElement.minHeightProperty, 0.0),
                                (FrameworkElement.maxWidthProperty, 690.0), (FrameworkElement.maxHeightProperty, alto)] {
            marco.setters.append(Setter(medida, valor))
        }
        flyout.flyoutPresenterStyle = marco
    }

    /// El panel de una carpeta va a la izquierda del menú: con él alineado a la derecha de su botón, no se mueve al salir.
    private func contenido(_ entradas: [Entrada], ancho: Double, alLado: ((Int) -> Void)?) -> StackPanel {
        let conjunto = StackPanel(), panel = StackPanel()
        conjunto.orientation = .horizontal
        conjunto.margin = Self.cubreMarco
        conjunto.spacing = 1
        for (panel, visible) in [(lateral, false), (panel, true)] {
            panel.minWidth = ancho
            panel.padding = Thickness(left: 6, top: 6, right: 6, bottom: 6)
            panel.spacing = 1
            panel.verticalAlignment = .top
            panel.visibility = visible ? .visible : .collapsed
            conjunto.children.append(panel)
        }
        lateral.background = estilo.barra
        lateral.pointerEntered.addHandler { [weak self] _, _ in self?.turno += 1 }
        lateral.pointerExited.addHandler { [weak self] _, _ in self?.cerrarLateral() }
        estilo.rayaMenu(panel)
        rellenar(panel, entradas, grupos: [])
        propias = filas.count
        // (antes que los botones: Intro y espacio son para la fila encendida, no para la que tiene el foco al abrirlo)
        panel.previewKeyDown.addHandler { [weak self] _, args in
            guard let self, let args else { return }
            switch args.key {
            case .down: mover(1)
            case .up: mover(-1)
            case .enter, .space: if let encendida { filas[encendida].pulsar() }
            case .left, .right:
                guard let alLado else { return }
                elegir { alLado(args.key == .left ? -1 : 1) }
            default: return
            }
            args.handled = true
        }
        return conjunto
    }

    private func detalle(_ texto: String) -> TextBlock {
        EstiloMac.letra(texto.replacingOccurrences(of: "Mayús", with: L("Mayús")), tamano: 10.5, color: estilo.apagado)
    }

    private func rellenar(_ panel: StackPanel, _ entradas: [Entrada], grupos: [StackPanel]?) {
        for entrada in entradas {
            switch entrada {
            case .orden(let texto, let glifo, let logo, let tecla, let activa, let peligro, let tinte, let ayuda, let id, let accion):
                let icono = glifo.map { EstiloMac.icono($0, tamano: 11, color: tinte ?? estilo.acento2) }
                let dibujo = logo.map { LogoSesion.vista($0, lado: 13, ancho: amplio ? 16 : 15, pincel: tinte ?? estilo.acento2) }
                let (boton, vista) = fila(texto, icono: icono, logo: dibujo, tinte: tinte, activa: activa, color: peligro ? estilo.mal : estilo.texto,
                                          grupos: grupos, al: tecla.map(detalle),
                                          pulsar: { [weak self] in self?.elegir(accion) })
                if let ayuda { ToolTipService.setToolTip(boton, ayuda) }
                if let id { AutomationProperties.setAutomationId(boton, id) }
                panel.children.append(vista)
            case .opcion(let texto, let esta, let accion):
                // (sin marca, el hueco se queda: los textos van alineados)
                let marca = EstiloMac.icono(esta ? Glifo.hecho : "", tamano: 11, color: estilo.acento2)
                if esta { marcada = filas.count }
                panel.children.append(fila(texto, icono: marca, color: estilo.texto, grupos: grupos, al: nil,
                                           pulsar: { [weak self] in self?.elegir(accion) }).vista)
            case .carpeta(let nombre, let cuantas, let sangria, let ayuda, let hijas, let accion):
                let (boton, vista) = fila(nombre, icono: EstiloMac.icono(Glifo.carpeta, tamano: 11, color: estilo.acento2),
                                          color: estilo.texto, sangria: Double(sangria) * 14, grupos: grupos, al: detalle("\(cuantas) ›"),
                                          pulsar: { [weak self] in self?.elegir(accion) })
                ToolTipService.setToolTip(boton, ayuda)
                boton.pointerEntered.addHandler { [weak self] _, _ in self?.mostrarLateral(hijas()) }
                boton.pointerExited.addHandler { [weak self] _, _ in self?.cerrarLateral() }
                panel.children.append(vista)
            case .lista(let hijas, let maximo):
                let dentro = StackPanel(), visor = ScrollViewer()
                dentro.spacing = 1
                rellenar(dentro, hijas, grupos: grupos)
                visor.content = dentro
                visor.height = min(Double(hijas.count), maximo) * (alto + 1)
                visor.verticalScrollBarVisibility = .auto
                visor.horizontalScrollBarVisibility = .disabled
                panel.children.append(visor)
            case .color(let texto, let detalle, let muestra, let accion):
                let cuadro = Border()
                cuadro.width = 11
                cuadro.height = 11
                cuadro.cornerRadius = EstiloMac.radio(2)
                cuadro.background = muestra
                let hueco = EstiloMac.letra(detalle, tamano: 10, color: estilo.apagado)
                hueco.fontFamily = EstiloMac.fuenteMono
                panel.children.append(fila(texto, cuadro: cuadro, color: estilo.texto, grupos: grupos, al: hueco,
                                           pulsar: { [weak self] in self?.elegir(accion) }).vista)
            case .titulo(let texto):
                panel.children.append(Self.titulo(texto, estilo))
            case .nota(let texto):
                let nota = EstiloMac.letra(texto, tamano: 10.5, color: estilo.apagado)
                nota.margin = Thickness(left: 10, top: 0, right: 10, bottom: 4)
                panel.children.append(nota)
            case .submenu(let texto, let glifo, let activa, let hijas):
                submenu(texto, glifo, activa: activa, hijas, en: panel, grupos: grupos)
            case .separador:
                panel.children.append(Self.separador(estilo))
            }
        }
    }

    /// Lo de una carpeta, al lado, mientras el ratón esté en ella o en su panel: al salir de los dos se cierra tras un momento,
    /// lo justo para pasar de una a otro.
    private func mostrarLateral(_ entradas: [Entrada]) {
        turno += 1
        lateral.children.clear()
        filas.removeSubrange(propias...)
        estilo.rayaMenu(lateral)
        rellenar(lateral, entradas, grupos: nil)
        lateral.visibility = .visible
    }

    private func cerrarLateral() {
        turno += 1
        let mio = turno
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            if let self, turno == mio { lateral.visibility = .collapsed }
        }
    }

    /// Título de un grupo (`MenuHeader` del Mac).
    static func titulo(_ texto: String, _ estilo: EstiloMac) -> TextBlock {
        let etiqueta = EstiloMac.letra(texto.uppercased(), tamano: 9.5, peso: 700, color: estilo.apagado)
        etiqueta.characterSpacing = estilo.espaciado(9.5)
        etiqueta.margin = Thickness(left: 10, top: 4, right: 10, bottom: 2)
        return etiqueta
    }

    /// Raya entre grupos (`MenuDivider` del Mac).
    static func separador(_ estilo: EstiloMac) -> Border {
        let raya = Border()
        raya.background = estilo.panel
        raya.height = 1
        raya.margin = Thickness(left: 6, top: 4, right: 6, bottom: 4)
        return raya
    }

    /// Se despliega dentro del mismo panel (▸ / ▾), como `ThemedSubmenu`.
    private func submenu(_ texto: String, _ glifo: String?, activa: Bool, _ hijas: [Entrada], en panel: StackPanel,
                         grupos: [StackPanel]?) {
        let flecha = EstiloMac.icono(Glifo.flechaDerecha, tamano: 9, color: estilo.texto)
        let grupo = StackPanel()
        grupo.spacing = 1
        grupo.padding = Thickness(left: 12, top: 0, right: 0, bottom: 0)
        let raya = Border()
        raya.width = 1
        raya.horizontalAlignment = .left
        raya.margin = Thickness(left: 6, top: 0, right: 0, bottom: 0)
        raya.background = EstiloMac.pincel(estilo.tema.accent2, alfa: 0.3)
        let desplegado = Grid()
        desplegado.children.append(raya)
        desplegado.children.append(grupo)
        desplegado.visibility = .collapsed
        grupo.visibility = .collapsed
        let numero = filas.count
        let icono = glifo.map { EstiloMac.icono($0, tamano: 11, color: estilo.acento2) }
        let (boton, vista) = fila(texto, icono: icono, activa: activa, color: estilo.texto, velo: 0.1, grupos: grupos,
                                  al: flecha) { [weak self] in
            let abrir = grupo.visibility == .collapsed
            grupo.visibility = abrir ? .visible : .collapsed
            desplegado.visibility = grupo.visibility
            flecha.text = abrir ? Glifo.flechaAbajo : Glifo.flechaDerecha
            if let boton = self?.filas[numero].boton {
                AutomationProperties.setHelpText(boton, abrir ? L("desplegado") : L("plegado"))
            }
        }
        AutomationProperties.setHelpText(boton, L("plegado"))
        rellenar(grupo, hijas, grupos: grupos.map { $0 + [grupo] })
        panel.children.append(vista)
        panel.children.append(desplegado)
    }

    /// Una fila con el icono (11, en `accent2`), el texto (12) y, a la derecha, su tecla o la flecha.
    private func fila(_ texto: String, icono: TextBlock? = nil, logo: WinUI.Path? = nil, tinte: SolidColorBrush? = nil, cuadro: Border? = nil,
                      activa: Bool = true, color: SolidColorBrush, velo: Double = 0.14, sangria: Double = 0,
                      grupos: [StackPanel]?, al derecha: TextBlock?,
                      pulsar: @escaping () -> Void) -> (boton: Button, vista: Grid) {
        let boton = Button()
        estilo.plano(boton)
        boton.cornerRadius = EstiloMac.radio(estilo.tema.cornerRadius ?? 4)
        boton.height = alto
        boton.minHeight = 0
        boton.padding = Thickness(left: 10 + sangria, top: 0, right: 10, bottom: 0)
        boton.isEnabled = activa
        boton.opacity = activa ? 1 : 0.4
        boton.useSystemFocusVisuals = false                      // (la fila de las flechas se resalta como la del ratón)
        EstiloMac.conservarColores(boton, encima: estilo.acento(alfa: velo), pulsado: estilo.acento(alfa: velo + 0.1))
        let nombre = EstiloMac.letra("", tamano: 12, color: color)
        EstiloMac.poner(texto, en: nombre)
        nombre.margin = Thickness(left: icono == nil && logo == nil && cuadro == nil ? 0 : amplio ? 9 : 8, top: 0, right: derecha == nil ? 0 : 14, bottom: 0)
        icono?.width = amplio ? 16 : 15
        let piezas = [icono as FrameworkElement?, logo, cuadro].compactMap { $0 }
        boton.content = PiezasExplorador.enFila([(.auto, piezas), (.star, [nombre]), (.auto, derecha.map { [$0] } ?? [])])
        AutomationProperties.setName(boton, texto)
        AutomationProperties.setAutomationControlType(boton, .menuItem)
        let (vista, barra) = estilo.conBarra(boton)
        let numero = filas.count
        filas.append(Fila(boton: boton, barra: barra, nombre: nombre, icono: icono, logo: logo, colorIcono: tinte ?? estilo.acento2,
                          color: color, velo: velo, grupos: grupos, pulsar: pulsar))
        boton.click.addHandler { _, _ in pulsar() }
        boton.pointerEntered.addHandler { [weak self] _, _ in self?.encender(numero) }
        boton.pointerExited.addHandler { [weak self] _, _ in
            if self?.encendida == numero { self?.encender(nil) }
        }
        return (boton, vista)
    }

    private func elegir(_ accion: @escaping () -> Void) {
        elegida = accion
        try? flyout.hide()
    }

    /// Una sola fila resaltada, la del ratón o la de las flechas: el acento de fondo, su texto en acento y la barra de
    /// la izquierda en los temas que brillan.
    private func encender(_ nueva: Int?) {
        func pintar(_ i: Int, _ si: Bool) {
            let fila = filas[i]
            fila.boton.background = si ? estilo.acento(alfa: fila.velo) : estilo.transparente
            fila.barra.visibility = si && estilo.brilla ? .visible : .collapsed
            fila.icono?.foreground = si ? estilo.acento : fila.colorIcono
            fila.logo?.fill = si ? estilo.acento : fila.colorIcono
            if fila.color !== estilo.mal { fila.nombre.foreground = si ? estilo.acento : fila.color }
        }
        if let encendida, filas.indices.contains(encendida) { pintar(encendida, false) }
        encendida = nueva
        if let nueva { pintar(nueva, true) }
    }

    /// Las filas a las que llegan las flechas: encendidas y a la vista.
    private var alcanzables: [Int] {
        filas.indices.filter { i in filas[i].boton.isEnabled && filas[i].grupos?.allSatisfy { $0.visibility == .visible } == true }
    }

    /// La de abajo (1) o la de arriba (-1); de la última se pasa a la primera.
    private func mover(_ paso: Int) {
        let orden = alcanzables
        guard !orden.isEmpty else { return }
        let i = encendida.flatMap(orden.firstIndex(of:)).map { $0 + paso } ?? (paso > 0 ? 0 : orden.count - 1)
        let nueva = orden[(i + orden.count) % orden.count]
        encender(nueva)
        _ = try? filas[nueva].boton.focus(.keyboard)
    }
}
