import Foundation
import NetDeckCore
import struct UWP.Color
import struct UWP.FontWeight
import struct WindowsFoundation.Point
import WinUI

/// El marco de la ventana como el del Mac (barra con pestañas e iconos, barra lateral, barra de estado): los colores
/// salen del tema elegido, como allí; sin tema, los de Liquid Glass.
struct EstiloMac {
    static let idPorDefecto = "liquid-glass"
    static var fuenteInterfaz = FontFamily("Segoe UI Variable, Segoe UI")
    static let fuenteIconos = FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets")
    /// La de rutas y listados (el `mono` del Mac).
    static let fuenteMono = FontFamily("Cascadia Mono, Consolas")
    /// El del tema elegido ahora (lo fija `aplicarMarco`): para lo que se pinta fuera del marco o sin recibirlo.
    static var actual = EstiloMac(tema: nil)

    let tema: Theme
    let fondo: SolidColorBrush
    let barra: SolidColorBrush
    let panel: SolidColorBrush
    let pestana: SolidColorBrush
    let sobrePestana: SolidColorBrush
    let acento: SolidColorBrush
    let acento2: SolidColorBrush
    let bien: SolidColorBrush
    let mal: SolidColorBrush
    let especial: SolidColorBrush
    let aviso: SolidColorBrush
    let apagado: SolidColorBrush
    let texto: SolidColorBrush
    let linea: SolidColorBrush
    let transparente = SolidColorBrush(Color(a: 0, r: 0, g: 0, b: 0))

    init(tema elegido: Theme?) {
        // Opaco: WinUI pinta el terminal con fondo liso, y así las barras no dependen de lo que haya detrás.
        let t = (elegido ?? TemasTerminal.tema(id: Self.idPorDefecto) ?? Theme.builtIn).solid
        tema = t
        fondo = Self.pincel(t.background)
        barra = Self.pincel(t.bar)
        panel = Self.pincel(t.panel)
        pestana = Self.pincel(t.tab)
        sobrePestana = Self.pincel(t.onTab)
        acento = Self.pincel(t.accent)
        acento2 = Self.pincel(t.accent2)
        bien = Self.pincel(t.good)
        mal = Self.pincel(t.bad)
        especial = Self.pincel(t.special)
        aviso = Self.pincel(t.warning)
        apagado = Self.pincel(t.dim)
        texto = Self.pincel(t.text)
        linea = Self.pincel(t.line)
    }

    static func pincel(_ c: RGB, alfa: Double = 1) -> SolidColorBrush {
        func canal(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v.rounded()))) }
        return SolidColorBrush(Color(a: canal(255 * alfa * c.a), r: canal(c.r), g: canal(c.g), b: canal(c.b)))
    }

    static func color(_ c: RGB) -> Color {
        func canal(_ v: Double) -> UInt8 { UInt8(max(0, min(255, v.rounded()))) }
        return Color(a: 255, r: canal(c.r), g: canal(c.g), b: canal(c.b))
    }

    func panel(alfa: Double) -> SolidColorBrush { Self.pincel(tema.panel, alfa: alfa) }
    func acento(alfa: Double) -> SolidColorBrush { Self.pincel(tema.accent, alfa: alfa) }

    static func radio(_ r: Double) -> CornerRadius { CornerRadius(topLeft: r, topRight: r, bottomRight: r, bottomLeft: r) }

    // MARK: Halo de neón (el `.shadow(color:radius:)` del Mac, sin Composition: aros, degradados y `NeonGlow`)
    // no verificado en Windows

    /// Con halo: el estilo de neón o «brillo = sí» (`Theme.glows`, la regla del Mac).
    var brilla: Bool { tema.glows }
    /// El radio de la sombra del Mac, o 0 si el tema no brilla (el `glow(_:)` del Mac).
    func halo(_ r: Double) -> Double { brilla ? r : 0 }
    /// Esquina superior derecha cortada de las pestañas y del chip «VISTA» en neón (`ChamferShape` del Mac); nil en los
    /// demás, con las esquinas de `esquinasPestana`.
    var chaflan: Double? { tema.style == .neon ? 9 : nil }
    var esquinasPestana: Double { tema.style == .fluent ? 6 : 10 }

    /// La separación entre las letras de un título (`Theme.titleTracking`, en puntos), en milésimas de la letra.
    func espaciado(_ tamano: Double, _ puntos: Double? = nil) -> Int32 {
        Int32(((puntos ?? tema.titleTracking) / tamano * 1000).rounded())
    }

    /// Enciende (o apaga) el halo de un elemento: `color` con la opacidad y el radio de la sombra del Mac.
    func halo(para h: Halo, color: Color, opacidad: Double, radio: Double, esquinas: Double = 6, encendido: Bool = true) {
        h.pintar(color, aros: NeonGlow.rings(radius: halo(radio), opacity: encendido ? opacidad : 0), esquinas: esquinas)
    }

    /// Punto de estado o de grabación (un círculo de `diametro`) con su halo detrás: aros concéntricos `NeonGlow.rings`,
    /// como los demás halos. (Con RadialGradientBrush, de Microsoft.UI.Xaml.Controls, la app se cerraba al arrancar con el
    /// runtime incluido: 0xC0000005 en esa DLL, run 46377875076 del CI.)
    func punto(_ color: Color, diametro: Double, opacidad: Double, radio: Double) -> Grid {
        let caja = Grid()
        caja.width = diametro
        caja.height = diametro
        caja.verticalAlignment = .center
        caja.isHitTestVisible = false
        for aro in NeonGlow.rings(radius: halo(radio), opacity: opacidad) {
            let fuera = aro.inner + aro.width                   // (de la orilla del punto hacia fuera)
            let luz = Ellipse()
            luz.width = diametro + 2 * fuera
            luz.height = diametro + 2 * fuera
            luz.margin = Thickness(left: -fuera, top: -fuera, right: -fuera, bottom: -fuera)   // (no agranda la caja)
            luz.stroke = SolidColorBrush(Self.conAlfa(color, aro.alpha))
            luz.strokeThickness = aro.width
            caja.children.append(luz)
        }
        let disco = Ellipse()
        disco.fill = SolidColorBrush(color)
        caja.children.append(disco)
        return caja
    }

    /// En qué borde de su celda va una línea fina de neón (la banda de su halo se centra en ella).
    enum Orilla { case arriba, abajo, izquierda, derecha }

    /// El halo de una línea fina de neón (`NeonLine` del Mac: barra de estado, separadores, barra de la fila elegida) en
    /// `banda`, una franja que se pone encima de la línea, centrada en ella (en la `orilla` de su celda) y sin recibir el
    /// ratón. Sin brillo, oculta.
    func lineaNeon(_ banda: Border, color: Color, opacidad: Double = 0.6, radio: Double = 3, grosor: Double = 1,
                   orilla: Orilla = .arriba) {
        let paradas = NeonGlow.lineStops(width: grosor, radius: halo(radio), opacity: opacidad)
        let alcance = NeonGlow.lineExtent(halo(radio))
        banda.isHitTestVisible = false
        banda.visibility = paradas.isEmpty ? .collapsed : .visible
        let pincel = LinearGradientBrush()
        switch orilla {
        case .arriba, .abajo:
            banda.verticalAlignment = orilla == .arriba ? .top : .bottom
            banda.height = grosor + 2 * alcance
            banda.margin = Thickness(left: 0, top: orilla == .arriba ? -alcance : 0, right: 0, bottom: orilla == .abajo ? -alcance : 0)
            pincel.startPoint = Point(x: 0.5, y: 0)
            pincel.endPoint = Point(x: 0.5, y: 1)
        case .izquierda, .derecha:
            banda.horizontalAlignment = orilla == .izquierda ? .left : .right
            banda.width = grosor + 2 * alcance
            banda.margin = Thickness(left: orilla == .izquierda ? -alcance : 0, top: 0, right: orilla == .derecha ? -alcance : 0, bottom: 0)
            pincel.startPoint = Point(x: 0, y: 0.5)
            pincel.endPoint = Point(x: 1, y: 0.5)
        }
        for p in paradas { pincel.gradientStops.append(Self.parada(color, p)) }
        banda.background = pincel
    }

    /// Un separador (`NeonLine(color: t.panel)` del Mac): la línea, el borde de 1 px de su celda, con el panel al 35 %,
    /// y su halo al 60 %, radio 3, en `banda`.
    func separador(_ borde: Border, banda: Border, orilla: Orilla) {
        borde.borderBrush = panel(alfa: 0.35)
        lineaNeon(banda, color: panel.color, orilla: orilla)
    }

    /// La barra de 2 px del borde izquierdo de una fila (la sesión elegida de la barra lateral, la opción con el ratón
    /// en un menú), con su halo (acento entero, radio 3, como el Mac). `fila` es el botón, que queda dentro de la rejilla
    /// que se devuelve (la que se pone en su lugar); la barra se enciende con su `visibility`.
    func conBarra(_ fila: Button) -> (vista: Grid, barra: Grid) {
        let vista = Grid()
        let barra = Grid()
        barra.isHitTestVisible = false
        barra.horizontalAlignment = .left
        let banda = Border()
        lineaNeon(banda, color: acento.color, opacidad: 1, grosor: 2, orilla: .izquierda)
        let linea = Border()
        linea.width = 2
        linea.horizontalAlignment = .left
        linea.background = acento
        barra.children.append(banda)
        barra.children.append(linea)
        barra.visibility = .collapsed
        vista.children.append(fila)
        vista.children.append(barra)
        return (vista, barra)
    }

    /// La raya de 2 px de arriba de los menús del Mac (acento al 80 %, sólo en los temas que brillan): el primer hijo de
    /// `panel`, que cubre su relleno de `relleno` px (las filas quedan donde estaban).
    func rayaMenu(_ panel: StackPanel, relleno: Double = 6) {
        guard brilla else { return }
        let raya = Border()
        raya.height = 2
        raya.background = acento(alfa: 0.8)
        raya.isHitTestVisible = false
        raya.margin = Thickness(left: -relleno, top: -relleno, right: -relleno, bottom: relleno - 2 - panel.spacing)
        panel.children.append(raya)
    }

    static func conAlfa(_ c: Color, _ alfa: Double) -> Color {
        Color(a: UInt8(max(0, min(255, (Double(c.a) * alfa).rounded()))), r: c.r, g: c.g, b: c.b)
    }

    private static func parada(_ c: Color, _ p: NeonGlow.Stop) -> GradientStop {
        let paso = GradientStop()
        paso.offset = p.offset
        paso.color = conAlfa(c, p.alpha)
        return paso
    }

    /// Forma de una pestaña (o del chip «VISTA»): en neón, el chaflán lo dibuja el halo detrás del botón, que queda
    /// transparente, y `encima` es el relleno al pasar el ratón; en los demás, el fondo del botón con sus esquinas.
    func formaPestana(_ boton: Button, halo h: Halo, relleno: SolidColorBrush, encima: SolidColorBrush,
                      pulsado: SolidColorBrush) {
        boton.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        guard let corte = chaflan else {
            boton.cornerRadius = Self.radio(esquinasPestana)
            boton.background = relleno
            Self.conservarColores(boton, encima: encima, pulsado: pulsado)
            return
        }
        boton.cornerRadius = Self.radio(0)
        boton.background = transparente
        Self.conservarColores(boton, encima: transparente, pulsado: transparente)
        h.chaflan(corte, relleno: relleno)
        boton.pointerEntered.addHandler { [weak h] _, _ in h?.relleno = encima }
        boton.pointerExited.addHandler { [weak h] _, _ in h?.relleno = relleno }
    }

    static func icono(_ glifo: String, tamano: Double = 14, color: Brush? = nil) -> TextBlock {
        let t = TextBlock()
        t.text = glifo
        t.fontFamily = fuenteIconos
        t.fontSize = tamano
        t.verticalAlignment = .center
        t.horizontalAlignment = .center
        if let color { t.foreground = color }
        return t
    }

    /// Cambia en caliente la letra de la interfaz en todo lo que ya está en pantalla bajo `raiz`: los textos de `letra`
    /// la fijan al crearse y los controles la toman de `ContentControlThemeFontFamily`, que no se vuelve a leer al
    /// cambiarlo (el autor, el 09-12: «en algún sitio sigue estando la que puse antes de cerrar»). Sólo cambia lo que
    /// tenía la letra `vieja`, y nunca dentro del terminal, que lleva la suya (`VistaTerminal.nombreSuperficie`).
    static func cambiarFuente(en raiz: DependencyObject, de vieja: String, a nueva: FontFamily) {
        if let elemento = raiz as? FrameworkElement, elemento.name == VistaTerminal.nombreSuperficie { return }
        if let texto = raiz as? TextBlock, texto.fontFamily?.source == vieja {
            texto.fontFamily = nueva
        } else if let control = raiz as? Control, control.fontFamily?.source == vieja {
            control.fontFamily = nueva
        }
        let hijos = VisualTreeHelper.getChildrenCount(raiz)
        guard hijos > 0 else { return }
        for i in 0..<hijos {
            if let hijo = VisualTreeHelper.getChild(raiz, i) { cambiarFuente(en: hijo, de: vieja, a: nueva) }
        }
    }

    /// Los signos que no valen como letra: Segoe UI no trae «⏻» (salía un cuadro vacío) y «⚠» salía como emoji amarillo.
    private static let signos: [Unicode.Scalar: String] = ["\u{23FB}": Glifo.encendido, "\u{26A0}": Glifo.aviso]

    /// El texto, con esos signos en la fuente de los iconos y el color de la letra; para el lector de pantalla, tal cual.
    static func poner(_ texto: String, en t: TextBlock) {
        func signo(_ c: Character) -> String? { c.unicodeScalars.first.flatMap { signos[$0] } }
        guard texto.contains(where: { signo($0) != nil }) else {
            t.text = texto
            AutomationProperties.setName(t, "")
            return
        }
        t.text = ""
        func trozo(_ s: String, _ fuente: FontFamily? = nil) {
            guard !s.isEmpty else { return }
            let run = Run()
            run.text = s
            if let fuente { run.fontFamily = fuente }
            t.inlines.append(run)
        }
        var letras = ""
        for c in texto {
            guard let glifo = signo(c) else { letras.append(c); continue }
            trozo(letras)
            trozo(glifo, fuenteIconos)
            letras = ""
        }
        trozo(letras)
        AutomationProperties.setName(t, texto)
    }

    /// `Tag` del Mac: un texto pequeño con el borde fino de su color.
    func etiqueta(_ texto: String, _ color: RGB, tamano: Double = 9.5, alfa: Double = 0.6) -> Border {
        let letra = Self.letra(texto, tamano: tamano, peso: 700, color: Self.pincel(color))
        letra.characterSpacing = espaciado(tamano, 1)
        let caja = Border()
        caja.child = letra
        caja.borderBrush = Self.pincel(color, alfa: alfa)
        caja.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        caja.cornerRadius = Self.radio(4)
        caja.padding = Thickness(left: 7, top: 2, right: 7, bottom: 2)
        caja.verticalAlignment = .center
        return caja
    }

    static func letra(_ texto: String, tamano: Double, peso: UInt16 = 400, color: Brush? = nil) -> TextBlock {
        let t = TextBlock()
        t.text = texto
        t.fontSize = tamano
        t.fontFamily = fuenteInterfaz
        t.fontWeight = FontWeight(weight: peso)
        t.verticalAlignment = .center
        t.textTrimming = .characterEllipsis
        if let color { t.foreground = color }
        return t
    }

    /// Botón plano (sin borde ni relleno): filas de la barra lateral y pie. `fijo`: el fondo de lo elegido, también con el
    /// ratón encima: su letra es la de ese color y sobre el gris de los demás no se lee en muchos temas.
    func plano(_ boton: Button, fijo: SolidColorBrush? = nil) {
        boton.background = fijo ?? transparente
        boton.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        boton.cornerRadius = Self.radio(6)
        boton.horizontalAlignment = .stretch
        boton.horizontalContentAlignment = .stretch
        if let fijo { Self.conservarColores(boton, encima: fijo, pulsado: fijo) }
    }

    /// Un campo de texto como los del Mac: el borde de acento, a `borde` y más vivo con el foco.
    func vestirCampo(_ caja: TextBox, fondo: SolidColorBrush, borde: Double) {
        caja.background = fondo
        caja.foreground = texto
        caja.borderBrush = acento(alfa: borde)
        guard let recursos = caja.resources else { return }
        for estado in ["PointerOver", "Focused"] { _ = recursos.insert("TextControlBackground" + estado, fondo) }
        _ = recursos.insert("TextControlBorderBrushPointerOver", acento(alfa: borde))
        _ = recursos.insert("TextControlBorderBrushFocused", acento(alfa: 0.85))
    }

    /// Los controles de WinUI con los colores del tema y no con los de Windows (G1 de PENDIENTE): botones, campos,
    /// desplegables, casillas, interruptores, menús, ayudas y el texto por defecto. Se ponen en los recursos del marco y
    /// los heredan todos los paneles de la tarjeta emergente; lo que ya lleva su color (iconos, pestañas, filas) no cambia.
    func vestirControles(_ recursos: ResourceDictionary) {
        let sobreAcento = Self.pincel(tema.accent.readable)
        let valores: [(SolidColorBrush, [String])] = [
            (texto, ["TextFillColorPrimaryBrush", "SystemControlForegroundBaseHighBrush", "ButtonForeground", "TextControlForeground",
                     "TextControlForegroundPointerOver", "TextControlForegroundFocused", "ComboBoxForeground",
                     "ComboBoxForegroundPointerOver", "ComboBoxForegroundPressed", "ComboBoxItemForeground",
                     "ComboBoxItemForegroundPointerOver", "ComboBoxItemForegroundSelected", "CheckBoxForegroundUnchecked",
                     "CheckBoxForegroundChecked", "RadioButtonForeground", "ToggleSwitchContentForeground",
                     "ToggleSwitchHeaderForeground", "MenuFlyoutItemForeground", "MenuFlyoutItemForegroundPointerOver",
                     "MenuFlyoutItemForegroundPressed", "MenuFlyoutSubItemForeground", "ToolTipForeground",
                     "ListViewItemForeground", "ListViewItemForegroundPointerOver", "HyperlinkButtonForeground",
                     "ComboBoxDropDownGlyphForeground", "TextControlButtonForeground"]),
            (apagado, ["TextFillColorSecondaryBrush", "TextFillColorTertiaryBrush", "TextFillColorDisabledBrush",
                       "TextControlPlaceholderForeground", "TextControlPlaceholderForegroundPointerOver",
                       "TextControlPlaceholderForegroundFocused", "TextControlHeaderForeground", "ComboBoxPlaceHolderForeground",
                       "TextControlForegroundDisabled", "ComboBoxForegroundDisabled",
                       "MenuFlyoutItemKeyboardAcceleratorTextForeground", "ToggleSwitchKnobFillOff"]),
            // (un botón: `ThemedButtonStyle`; apagado, al 45 %)
            (panel(alfa: 0.6), ["ButtonBackground", "ComboBoxBackground", "ToggleButtonBackground"]),
            (panel(alfa: 0.9), ["ButtonBackgroundPointerOver", "ComboBoxBackgroundPointerOver",
                                "ToggleButtonBackgroundPointerOver"]),
            (panel, ["ButtonBackgroundPressed", "ToggleButtonBackgroundPressed"]),
            (panel(alfa: 0.27), ["ButtonBackgroundDisabled"]),
            (Self.pincel(tema.text, alfa: 0.45), ["ButtonForegroundDisabled"]),
            (acento(alfa: 0.135), ["ButtonBorderBrushDisabled"]),
            (acento(alfa: 0.85), ["ButtonBorderBrushPointerOver", "ButtonBorderBrushPressed", "TextControlBorderBrushFocused"]),
            (acento(alfa: 0.3), ["ButtonBorderBrush", "ToggleButtonBorderBrush", "ComboBoxBackgroundPressed",
                                 "ComboBoxItemBackgroundSelected", "ComboBoxItemBackgroundSelectedPointerOver",
                                 "ListViewItemBackgroundSelected", "ListViewItemBackgroundSelectedPointerOver"]),
            (panel(alfa: 0.3), ["ComboBoxBackgroundDisabled"]),
            (acento(alfa: 0.6), ["ComboBoxBorderBrush", "CheckBoxCheckBackgroundStrokeUnchecked"]),
            (acento(alfa: 0.4), ["ToggleSwitchStrokeOff"]),
            (acento, ["ButtonForegroundPointerOver", "ButtonForegroundPressed", "ComboBoxBorderBrushPointerOver",
                      "ComboBoxBorderBrushPressed", "ComboBoxBorderBrushFocused", "HyperlinkButtonForegroundPointerOver"]),
            (acento(alfa: 0.35), ["ComboBoxDropDownBorderBrush", "MenuFlyoutPresenterBorderBrush",
                                  "FlyoutBorderThemeBrush", "ToolTipBorderBrush"]),
            (panel, ["ToggleSwitchFillOff", "ToggleSwitchFillOffPointerOver", "CheckBoxCheckBackgroundFillUnchecked"]),
            // (un campo: `ThemedTextFieldStyle`)
            (Self.pincel(tema.background, alfa: 0.75), ["TextControlBackground", "TextControlBackgroundPointerOver",
                                                        "TextControlBackgroundFocused"]),
            (Self.pincel(tema.background, alfa: 0.35), ["TextControlBackgroundDisabled"]),
            (acento(alfa: 0.25), ["TextControlBorderBrush", "TextControlBorderBrushPointerOver"]),
            (barra, ["ComboBoxDropDownBackground", "MenuFlyoutPresenterBackground", "FlyoutPresenterBackground",
                     "ToolTipBackground"]),
            (panel, ["MenuFlyoutItemBackgroundPointerOver", "MenuFlyoutItemBackgroundPressed", "ComboBoxItemBackgroundPointerOver",
                     "ComboBoxItemBackgroundPressed", "ListViewItemBackgroundPointerOver", "MenuFlyoutSeparatorBackground",
                     "MenuFlyoutSubItemBackgroundPointerOver"]),
            (sobreAcento, ["ToggleSwitchKnobFillOn", "ToggleSwitchKnobFillOnPointerOver", "ToggleSwitchKnobFillOnPressed",
                           "CheckBoxCheckGlyphForegroundChecked", "CheckBoxCheckGlyphForegroundCheckedPointerOver"]),
            (acento, ["AccentFillColorDefaultBrush", "AccentFillColorSecondaryBrush", "AccentFillColorTertiaryBrush",
                      "ToggleSwitchFillOn", "ToggleSwitchFillOnPointerOver", "ToggleSwitchFillOnPressed",
                      "SliderTrackValueFill", "SliderTrackValueFillPointerOver", "SliderTrackValueFillPressed",
                      "SliderThumbBackground", "SliderThumbBackgroundPointerOver", "SliderThumbBackgroundPressed",
                      "CheckBoxCheckBackgroundFillChecked", "CheckBoxCheckBackgroundFillCheckedPointerOver",
                      "CheckBoxCheckBackgroundStrokeChecked", "ComboBoxItemPillFillBrush",
                      "ProgressBarForeground"]),
        ]
        for (pincel, claves) in valores {
            for clave in claves { _ = recursos.insert(clave, pincel) }
        }
        // La letra de la interfaz también en los controles de WinUI (botones, campos, desplegables, menús): sin esto sólo la
        // usaban los textos hechos con `letra` y el resto seguía en Segoe UI.
        _ = recursos.insert("ContentControlThemeFontFamily", Self.fuenteInterfaz)
        _ = recursos.insert("ControlContentThemeFontSize", 12.0)
    }

    /// Con el ratón encima o pulsado, la plantilla de Button pone su gris y pisa el color del tema (la pestaña elegida se
    /// veía gris al hacer clic): se fijan los colores de esos dos estados en el propio botón.
    static func conservarColores(_ boton: Button, encima: SolidColorBrush, pulsado: SolidColorBrush, borde: SolidColorBrush? = nil) {
        guard let recursos = boton.resources else { return }
        _ = recursos.insert("ButtonBackgroundPointerOver", encima)
        _ = recursos.insert("ButtonBackgroundPressed", pulsado)
        if let borde {
            _ = recursos.insert("ButtonBorderBrushPointerOver", borde)
            _ = recursos.insert("ButtonBorderBrushPressed", borde)
        }
    }
}

/// El halo de neón de un elemento, como la sombra de color del Mac: aros concéntricos (`NeonGlow.rings`) por fuera y
/// detrás, que no reciben el ratón ni agrandan el elemento (márgenes negativos). `envolviendo` mete el elemento en una
/// rejilla con ellos (se coloca `vista` en su lugar, con su margen y su fila); `en` los pone detrás de lo que ya hay
/// en una rejilla (`fuera`: el grosor del borde que la rodea). Se pinta con `EstiloMac.halo(para:…)`.
/// no verificado en Windows
final class Halo {
    let vista: Grid
    private let capa = Grid()
    private let fondo = WinUI.Path()
    private var color = Color(a: 0, r: 0, g: 0, b: 0)
    private var aros: [NeonGlow.Ring] = []
    private var esquinas = 0.0
    private var corte: Double?
    /// El relleno de la pestaña con chaflán (lo cambia el ratón).
    var relleno: Brush? {
        get { fondo.fill }
        set { fondo.fill = newValue }
    }

    init(envolviendo elemento: FrameworkElement) {
        vista = Grid()
        capa.isHitTestVisible = false
        fondo.isHitTestVisible = false
        vista.children.append(capa)
        vista.children.append(fondo)
        vista.children.append(elemento)
        vista.sizeChanged.addHandler { [weak self] _, _ in
            if self?.corte != nil { self?.dibujar() }
        }
    }

    init(en rejilla: Grid, fuera: Double = 0, filas: Int32 = 1) {
        vista = rejilla
        capa.isHitTestVisible = false
        capa.margin = Thickness(left: -fuera, top: -fuera, right: -fuera, bottom: -fuera)
        Grid.setRowSpan(capa, filas)
        rejilla.children.insertAt(0, capa)
    }

    /// El borde de 1 px del contorno con chaflán (las fichas de la portada).
    var trazo: Brush? {
        get { fondo.stroke }
        set { fondo.stroke = newValue }
    }
    var grosor: Double {
        get { fondo.strokeThickness }
        set { fondo.strokeThickness = newValue }
    }

    /// Pestaña de neón: el relleno y los aros siguen la esquina cortada (se rehacen al cambiar de tamaño).
    func chaflan(_ corte: Double, relleno: Brush) {
        self.corte = corte
        fondo.fill = relleno
        dibujar()
    }

    func pintar(_ color: Color, aros: [NeonGlow.Ring], esquinas: Double) {
        self.color = color
        self.aros = aros
        self.esquinas = esquinas
        dibujar()
    }

    private func dibujar() {
        capa.children.clear()
        if let corte {
            let ancho = vista.actualWidth, alto = vista.actualHeight
            guard ancho > 0, alto > 0 else { return }
            fondo.data = Self.contorno(ancho, alto, corte: corte, fuera: 0, desde: 0)
            Self.sinMedida(fondo, ancho, alto, desde: 0)
            let alcance = aros.last.map { $0.inner + $0.width } ?? 0
            for aro in aros {
                let trazo = WinUI.Path()
                trazo.data = Self.contorno(ancho, alto, corte: corte, fuera: aro.inner + aro.width / 2, desde: alcance)
                trazo.stroke = SolidColorBrush(EstiloMac.conAlfa(color, aro.alpha))
                trazo.strokeThickness = aro.width
                Self.sinMedida(trazo, ancho, alto, desde: alcance)
                capa.children.append(trazo)
            }
            return
        }
        for aro in aros {
            let fuera = aro.inner + aro.width
            let borde = Border()
            borde.borderBrush = SolidColorBrush(EstiloMac.conAlfa(color, aro.alpha))
            borde.borderThickness = Thickness(left: aro.width, top: aro.width, right: aro.width, bottom: aro.width)
            borde.cornerRadius = EstiloMac.radio(esquinas > 0 ? esquinas + fuera : 0)
            borde.margin = Thickness(left: -fuera, top: -fuera, right: -fuera, bottom: -fuera)
            capa.children.append(borde)
        }
    }

    /// Un trazo cuyo dibujo empieza `e` px antes del elemento, sin que cuente al medir (un Path mide lo que su
    /// geometría: sin esto, la pestaña no podría encoger).
    private static func sinMedida(_ forma: WinUI.Path, _ ancho: Double, _ alto: Double, desde e: Double) {
        forma.stretch = .none
        forma.horizontalAlignment = .left
        forma.verticalAlignment = .top
        forma.margin = Thickness(left: -e, top: -e, right: -(ancho + e), bottom: -(alto + e))
    }

    /// El contorno con chaflán `d` px por fuera (el corte, a inglete: tan 22,5°), movido `e` px para que no tenga
    /// coordenadas negativas dentro de un trazo con margen −e.
    private static func contorno(_ ancho: Double, _ alto: Double, corte: Double, fuera d: Double, desde e: Double) -> PathGeometry {
        let k = 0.414_213_56 * d
        let puntos = [(-d, alto + d), (-d, -d), (ancho - corte + k, -d), (ancho + d, corte - k), (ancho + d, alto + d)]
        let figura = PathFigure()
        figura.isClosed = true
        figura.startPoint = Point(x: Float(puntos[0].0 + e), y: Float(puntos[0].1 + e))
        for (x, y) in puntos.dropFirst() {
            let recta = LineSegment()
            recta.point = Point(x: Float(x + e), y: Float(y + e))
            figura.segments.append(recta)
        }
        let geometria = PathGeometry()
        geometria.figures.append(figura)
        return geometria
    }
}

/// Los iconos: de cada SF Symbol del Mac, el de Segoe que más se le parece (códigos comprobados en las tablas de Segoe
/// Fluent Icons y Segoe MDL2 Assets: el mismo dibujo en Windows 11 y en Windows 10).
enum Glifo {
    static let mas = "\u{E710}"
    static let terminal = "\u{E756}"
    static let pegar = "\u{E77F}"
    static let grabar = "\u{E7C8}"
    static let tuneles = "\u{F003}"
    static let dividir = "\u{25EB}"
    static let llave = "\u{E8D7}"
    static let multiExec = "\u{E81E}"
    static let parar = "\u{E73B}"
    static let buscar = "\u{E721}"
    static let espacios = "\u{E8A9}"
    static let editar = "\u{E70F}"
    static let barraLateral = "\u{E90C}"
    static let panelDerecho = "\u{E90D}"
    static let menu = "\u{E700}"
    static let deslizadores = "\u{E9E9}"
    static let nuevaSesion = "\u{E7C4}"
    static let servidor = "\u{E968}"
    static let sugerencia = "\u{2726}"
    static let enviar = "\u{E8AB}"
    static let moverACarpeta = "\u{E8DE}"
    static let exploradorWindows = "\u{EC50}"
    static let desplegarAqui = "\u{E8C4}"
    static let ajustes = "\u{E713}"
    static let cerrar = "\u{E711}"
    static let importar = "\u{E896}"
    static let recargar = "\u{E72C}"
    static let carpeta = "\u{E8D5}"
    static let carpetaAbierta = "\u{E8B7}"
    static let flechaDerecha = "\u{E76C}"
    static let flechaAbajo = "\u{E70D}"
    static let estrella = "\u{E735}"
    static let encendido = "\u{E7E8}"
    static let recientes = "\u{E81C}"
    static let lista = "\u{E8FD}"
    static let red = "\u{E839}"
    static let serie = "\u{E88E}"
    static let disco = "\u{E8CE}"
    static let salto = "\u{E7A6}"
    static let conectar = "\u{E945}"
    static let intro = "\u{E751}"
    static let aviso = "\u{E7BA}"
    static let descargar = "\u{E896}"
    static let quitar = "\u{E738}"
    static let duplicar = "\u{E8C8}"
    static let papelera = "\u{E74D}"
    // Explorador SFTP/FTP
    static let atras = "\u{E76B}"
    static let adelante = "\u{E76C}"
    static let haciaIzquierda = "\u{E72B}"
    static let haciaDerecha = "\u{E72A}"
    static let agrandar = "\u{E740}"
    static let md5 = "\u{E8EF}"
    static let arriba = "\u{E74A}"
    static let abajo = "\u{E74B}"
    static let inicio = "\u{E80F}"
    static let nuevaCarpeta = "\u{E8F4}"
    static let subir = "\u{E898}"
    static let editarArchivo = "\u{E932}"
    static let borrar = "\u{E74D}"
    static let ver = "\u{E890}"
    static let ocultos = "\u{ED1A}"
    static let antena = "\u{E704}"
    static let masOpciones = "\u{E712}"
    static let copiar = "\u{E8C8}"
    static let cursorTexto = "\u{E933}"
    static let candado = "\u{E72E}"
    static let documento = "\u{E8A5}"
    static let enlace = "\u{E71B}"
    static let codigo = "\u{E943}"
    static let paquete = "\u{E7B8}"
    static let desconocido = "\u{E9CE}"
    static let error = "\u{E783}"
    static let espera = "\u{E916}"
    static let flechaArriba = "\u{E70E}"
    static let hecho = "\u{E73E}"
    static let completo = "\u{EC61}"
    static let deshacer = "\u{E7A7}"
    static let pausa = "\u{E769}"
    static let reproducir = "\u{E768}"
    /// El panel local del explorador («Este equipo», el monitor de Segoe).
    static let equipo = "\u{E7F4}"
}
