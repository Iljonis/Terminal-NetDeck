import NetDeckCore
import struct UWP.Color
import WinUI

/// La tarjeta de las hojas del Mac (Ajustes, Macros, Túneles…): encima de la ventana y una cada vez. Se cierra con su propio
/// botón o con Esc, no al pulsar fuera, para no perder lo escrito. // no verificado en Windows
final class TarjetaEmergente {
    private struct Hoja {
        let vista: ScrollViewer
        /// nil: el de su contenido, y la tarjeta centrada con él.
        let ancho: Double?
        /// El de la hoja del Mac, si cabe en la ventana; nil: el de su contenido.
        let alto: Double?
        let margen: Double
        /// Ajustes lleva su marco: más encendido con un tema de neón, más redondo con los demás.
        let ajustes: Bool
        /// Al abrirla, el teclado va a su primer campo, como en las hojas del Mac.
        let campo: Bool
        /// Lo que hace Ctrl+S.
        let guardar: (() -> Void)?
        /// Lo que hace Esc (el «Cerrar» del panel, que puede preguntar).
        let cancelar: () -> Void
    }

    let capa = Grid()
    var abierta: Bool { capa.visibility == .visible }
    /// La hoja de ahora.
    var vista: ScrollViewer? { actual?.vista }
    var alPulsarFuera: (() -> Void)?

    private let borde = Border()
    private let contenido = Grid()
    private lazy var brillo = BrilloControles(contenido, mientras: capa) { EstiloMac.actual }
    private var hojas: [Hoja] = []
    private var actual: Hoja?
    private var foco: RetenFoco?
    private var conFoco: Control?

    /// Tapa la ventana menos la barra de menús (`bajo`), que se apaga sola: con las pestañas y los iconos a mano, uno de ellos
    /// cambiaba de hoja sin preguntar por lo que estaba sin guardar.
    /// `tapada`: hay otra cosa encima (una hoja sobre ésta, una pregunta), que es la que tiene el teclado.
    func montar(en ventana: Grid, filas: Int, bajo: Double, tapada: @escaping () -> Bool) {
        capa.margin = Thickness(left: 0, top: bajo, right: 0, bottom: 0)
        capa.background = SolidColorBrush(Color(a: 115, r: 0, g: 0, b: 0))
        capa.visibility = .collapsed
        let interior = Grid()
        interior.children.append(contenido)
        interior.children.append(brillo.capa)
        borde.child = interior
        borde.margin = Thickness(left: 40, top: 20, right: 40, bottom: 20)
        borde.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        borde.verticalAlignment = .center
        borde.pointerPressed.addHandler { _, args in args?.handled = true }
        capa.children.append(borde)
        capa.pointerPressed.addHandler { [weak self] _, _ in self?.alPulsarFuera?() }
        capa.sizeChanged.addHandler { [weak self] _, _ in
            guard let self else { return }
            borde.maxHeight = max(200, capa.actualHeight - 40)
            ajustarAlto()
        }
        capa.gotFocus.addHandler { [weak self] _, args in self?.conFoco = args?.originalSource as? Control }
        Grid.setRowSpan(capa, Int32(filas))
        ventana.children.append(capa)
        foco = RetenFoco(capa, en: ventana, mientras: { [weak self] in self?.abierta == true && !tapada() },
                         enfocar: { [weak self] in self?.enfocar() ?? true })
    }

    func añadir(_ vista: ScrollViewer, ancho: Double? = nil, alto: Double? = nil, margen: Double = 8, ajustes: Bool = false,
                campo: Bool = true, guardar: (() -> Void)? = nil, cancelar: @escaping () -> Void) {
        vista.isTabStop = true
        vista.useSystemFocusVisuals = false
        vista.visibility = .collapsed
        contenido.children.append(vista)
        hojas.append(.init(vista: vista, ancho: ancho, alto: alto, margen: margen, ajustes: ajustes, campo: campo,
                           guardar: guardar, cancelar: cancelar))
    }

    private func ajustarAlto() {
        guard let actual, let alto = actual.alto else { return }
        actual.vista.height = max(200, min(alto, capa.actualHeight - 42 - 2 * actual.margen))
    }

    func vestir(_ e: EstiloMac) {
        let neon = e.tema.style == .neon, ajustes = actual?.ajustes == true
        borde.background = e.fondo
        borde.borderBrush = e.acento(alfa: !ajustes ? 0.5 : neon ? 0.6 : 0.25)
        borde.cornerRadius = EstiloMac.radio(!ajustes ? 12 : neon ? 6 : 14)
    }

    /// nil: se cierra.
    func mostrar(_ vista: ScrollViewer?) {
        let nueva = vista.flatMap { v in hojas.first { $0.vista === v } }
        for hoja in hojas { hoja.vista.visibility = hoja.vista === vista ? .visible : .collapsed }
        capa.visibility = nueva == nil ? .collapsed : .visible
        conFoco = nil
        actual = nueva
        guard let nueva else { return }
        borde.horizontalAlignment = nueva.ancho == nil ? .center : .stretch
        borde.maxWidth = nueva.ancho ?? 900
        borde.padding = Thickness(left: nueva.margen, top: nueva.margen, right: nueva.margen, bottom: nueva.margen)
        vestir(EstiloMac.actual)
        ajustarAlto()
        try? capa.updateLayout()
        foco?.pedir()
    }

    func cancelar() { actual?.cancelar() }
    func guardar() { actual?.guardar?() }

    /// Al volver de una pregunta o de un menú: a donde estaba.
    func recuperarFoco() { foco?.pedir() }

    private func enfocar() -> Bool {
        if let conFoco, (try? conFoco.focus(.programmatic)) == true { return true }
        guard let actual else { return true }
        if actual.campo, let caja = Self.primerCampo(actual.vista) { return (try? caja.focus(.programmatic)) == true }
        return (try? actual.vista.focus(.programmatic)) == true
    }

    private static func primerCampo(_ raiz: DependencyObject) -> Control? {
        if let vista = raiz as? UIElement, vista.visibility != .visible { return nil }
        if let clave = raiz as? PasswordBox { return clave.isEnabled ? clave : nil }
        if let caja = raiz as? TextBox { return caja.isEnabled && !caja.isReadOnly ? caja : nil }
        for i in 0..<max(0, VisualTreeHelper.getChildrenCount(raiz)) {
            if let hijo = VisualTreeHelper.getChild(raiz, i), let caja = primerCampo(hijo) { return caja }
        }
        return nil
    }
}

/// El teclado es de `capa` mientras esté abierta (una hoja o una pregunta): lo coge al abrirse, Tab no sale de ella y, si
/// algo de detrás se lo queda (un menú, al cerrarse, se lo devuelve a lo que lo tenía), vuelve.
final class RetenFoco {
    private let abierta: () -> Bool
    private let enfocar: () -> Bool
    private var dentro = false
    private var pendiente = false

    init(_ capa: Grid, en ventana: Grid, mientras abierta: @escaping () -> Bool, enfocar: @escaping () -> Bool) {
        self.abierta = abierta
        self.enfocar = enfocar
        capa.tabFocusNavigation = .cycle
        capa.layoutUpdated.addHandler { [weak self] _, _ in
            if let self, pendiente { pedir() }
        }
        capa.gotFocus.addHandler { [weak self] _, _ in self?.dentro = true }
        ventana.gotFocus.addHandler { [weak self] _, _ in
            guard let self else { return }
            defer { dentro = false }
            guard !dentro, abierta() else { return }
            _ = try? capa.dispatcherQueue?.tryEnqueue { [weak self] in self?.pedir() }
        }
    }

    /// Ahora o en cuanto se pueda: una caja no acepta el foco hasta que tiene tamaño.
    func pedir() { pendiente = abierta() && !enfocar() }
}
