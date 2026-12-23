import Foundation
import NetDeckCore
import struct WindowsFoundation.Size
import WinUI

/// Las piezas de los paneles y diálogos con las medidas y los colores de `ThemedForm.swift` del Mac. El botón con relleno
/// (`NeonButton`) es `BotonNeon`, y el desplegable (`ThemedPicker`), `Desplegable`. // no verificado en Windows
extension EstiloMac {
    /// Las esquinas del tema o, si no las fija, las de serie de la pieza (el `t.corner ?? 5` del Mac).
    func esquinas(_ deSerie: Double = 5) -> Double { tema.cornerRadius ?? deSerie }

    // MARK: - botones

    /// `ThemedButtonStyle`: el de todos los botones de las hojas, también el que acepta. `peligro`: el que borra.
    func vestir(_ b: Button, peligro: Bool = false) {
        let color = peligro ? tema.bad : tema.accent
        b.background = panel(alfa: 0.6)
        b.foreground = texto
        b.borderBrush = Self.pincel(color, alfa: 0.3)
        b.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        b.cornerRadius = Self.radio(esquinas())
        b.minHeight = 24
        b.padding = Thickness(left: 10, top: 2, right: 10, bottom: 2)
        Self.conservarColores(b, encima: panel(alfa: 0.9), pulsado: panel, borde: Self.pincel(color, alfa: 0.85))
        for estado in ["PointerOver", "Pressed"] { _ = b.resources?.insert("ButtonForeground" + estado, Self.pincel(color)) }
    }

    /// Texto (y glifo) de un botón. Sin color propio: lo hereda del botón, así cambia con él al pasar el ratón o apagarse.
    static func contenido(_ titulo: String, glifo: String? = nil) -> StackPanel {
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 6
        fila.horizontalAlignment = .center
        if let glifo { fila.children.append(icono(glifo, tamano: 11)) }
        fila.children.append(letra(titulo, tamano: 12, peso: 500))
        return fila
    }

    /// Pone `titulo` (y `glifo`) a un botón ya creado.
    func rotular(_ b: Button, _ titulo: String, glifo: String? = nil, peligro: Bool = false) {
        vestir(b, peligro: peligro)
        b.content = Self.contenido(titulo, glifo: glifo)
        AutomationProperties.setName(b, titulo)
    }

    func boton(_ titulo: String, id: String, glifo: String? = nil, peligro: Bool = false, activo: Bool = true,
               _ accion: @escaping () -> Void) -> Button {
        let b = Button()
        rotular(b, titulo, glifo: glifo, peligro: peligro)
        b.isEnabled = activo
        AutomationProperties.setAutomationId(b, id)
        b.click.addHandler { _, _ in accion() }
        return b
    }

    /// Los iconos sueltos de las barras de una hoja (`.buttonStyle(.borderless)` del Mac): sin borde ni fondo.
    func botonSuelto(_ glifo: String, _ ayuda: String, id: String, tamano: Double = 13, color: SolidColorBrush? = nil,
                     activo: Bool = true, _ accion: @escaping () -> Void) -> Button {
        let b = Button()
        plano(b)
        b.horizontalAlignment = .center
        b.content = Self.icono(glifo, tamano: tamano)
        b.foreground = color ?? texto
        b.padding = Thickness(left: 5, top: 4, right: 5, bottom: 4)
        b.isEnabled = activo
        Self.conservarColores(b, encima: panel(alfa: 0.9), pulsado: panel)
        ToolTipService.setToolTip(b, ayuda)
        AutomationProperties.setName(b, ayuda)
        AutomationProperties.setAutomationId(b, id)
        b.click.addHandler { _, _ in accion() }
        return b
    }

    /// La muestra de un color, que abre el selector (`ColorPicker` del Mac): no cambia con el ratón encima.
    func muestra(_ color: RGB, ayuda: String, ancho: Double = 30, _ accion: @escaping () -> Void) -> Button {
        let b = Button(), relleno = Self.pincel(color.opaque)
        vestir(b)
        b.background = relleno
        b.width = ancho
        b.height = 22
        b.minHeight = 0
        Self.conservarColores(b, encima: relleno, pulsado: relleno)
        AutomationProperties.setName(b, ayuda)
        ToolTipService.setToolTip(b, ayuda)
        b.click.addHandler { _, _ in accion() }
        return b
    }

    /// Un botón de icono que ahora no vale se apaga, como los del Mac (su plantilla no toca los colores que lleva puestos).
    static func activar(_ b: Button, _ si: Bool) {
        b.isEnabled = si
        b.opacity = si ? 1 : 0.4
    }

    /// `NeonLine(color: t.panel)`: la raya entre las partes de una hoja, con su halo.
    func raya(vertical: Bool = false) -> Grid {
        let g = Grid(), linea = Border(), banda = Border()
        linea.background = panel(alfa: 0.35)
        lineaNeon(banda, color: panel.color, orilla: vertical ? .izquierda : .arriba)
        let fuera = -NeonGlow.lineExtent(halo(3))
        banda.margin = vertical ? Thickness(left: fuera, top: 0, right: fuera, bottom: 0)
                                : Thickness(left: 0, top: fuera, right: 0, bottom: fuera)
        g.children.append(linea)
        g.children.append(banda)
        if vertical { g.width = 1 } else { g.height = 1 }
        return g
    }

    // MARK: - campos

    /// `ThemedTextFieldStyle`: las medidas de un campo (también el de contraseña); sus colores los pone `vestirControles`.
    func vestir(campo: Control) {
        campo.fontSize = 12.5
        campo.minHeight = 24
        campo.padding = Thickness(left: 7, top: 3, right: 7, bottom: 3)
        campo.cornerRadius = Self.radio(esquinas())
    }

    func campo(_ valor: String, indicacion: String = "", id: String, ancho: Double? = nil,
               _ cambiar: ((String) -> Void)? = nil) -> TextBox {
        let caja = TextBox()
        vestir(campo: caja)
        caja.text = valor
        caja.placeholderText = indicacion
        if let ancho { caja.width = ancho }
        AutomationProperties.setAutomationId(caja, id)
        if let cambiar { caja.textChanged.addHandler { origen, _ in cambiar((origen as? TextBox)?.text ?? "") } }
        return caja
    }

    /// `SecureField`: una contraseña, con su título dentro mientras está vacía.
    func secreto(_ titulo: String, _ valor: String = "", id: String, _ cambiar: @escaping (String) -> Void) -> PasswordBox {
        let caja = PasswordBox()
        vestir(campo: caja)
        caja.password = valor
        caja.placeholderText = titulo
        AutomationProperties.setAutomationId(caja, id)
        AutomationProperties.setName(caja, titulo)
        caja.passwordChanged.addHandler { origen, _ in cambiar((origen as? PasswordBox)?.password ?? "") }
        return caja
    }

    /// `themedEditor`: varias líneas, con la letra de los listados.
    func editor(_ valor: String, id: String, alto: Double, _ cambiar: @escaping (String) -> Void) -> TextBox {
        let caja = TextBox()
        caja.acceptsReturn = true                                // (antes que el texto: si no, se queda en la primera línea)
        caja.fontFamily = Self.fuenteMono
        caja.fontSize = 12
        caja.minHeight = alto
        caja.padding = Thickness(left: 6, top: 4, right: 6, bottom: 4)
        caja.cornerRadius = Self.radio(esquinas())
        caja.text = valor
        AutomationProperties.setAutomationId(caja, id)
        caja.textChanged.addHandler { origen, _ in cambiar(Self.saltosNormales((origen as? TextBox)?.text ?? "")) }
        return caja
    }

    /// (una caja de WinUI separa las líneas con «\r»)
    static func saltosNormales(_ s: String) -> String {
        s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    /// `ThemedCheckboxStyle`.
    func casilla(_ titulo: String, _ valor: Bool, id: String, _ cambiar: @escaping (Bool) -> Void) -> CheckBox {
        let c = CheckBox()
        c.content = Self.letra(titulo, tamano: 12)
        c.isChecked = valor
        c.minWidth = 0
        c.minHeight = 0
        c.padding = Thickness(left: 7, top: 1, right: 0, bottom: 0)
        AutomationProperties.setName(c, titulo)
        AutomationProperties.setAutomationId(c, id)
        c.click.addHandler { origen, _ in cambiar((origen as? CheckBox)?.isChecked == true) }
        return c
    }

    /// `ThemedSwitchStyle`, sin su etiqueta (va a la izquierda, en `fila`).
    func interruptor(_ valor: Bool, _ cambiar: @escaping (Bool) -> Void) -> ToggleSwitch {
        let s = ToggleSwitch()
        s.isOn = valor
        s.onContent = ""
        s.offContent = ""
        s.minWidth = 0
        s.minHeight = 0
        s.toggled.addHandler { origen, _ in
            if let s = origen as? ToggleSwitch { cambiar(s.isOn) }
        }
        return s
    }

    /// En una fila de formulario: WinUI reserva 40 de alto para un interruptor de 20. Así la fila mide lo que las demás (24 y su
    /// margen) y el control sigue midiendo 40, con toda su zona de clic.
    static let margenInterruptor = Thickness(left: 0, top: -8, right: 0, bottom: -8)

    // MARK: - textos

    /// El título de un panel («TÚNELES», «MACROS»): grueso y de acento, como en el Mac.
    func cabecera(_ titulo: String, tamano: Double = 17) -> TextBlock {
        Self.letra(titulo, tamano: tamano, peso: 700, color: acento)
    }

    func parrafo(_ s: String, tamano: Double = 12, apagado: Bool = false) -> TextBlock {
        let t = TextBlock()
        Self.poner(s, en: t)
        t.fontSize = tamano
        t.fontFamily = Self.fuenteInterfaz
        t.textWrapping = .wrap
        t.foreground = apagado ? self.apagado : texto
        return t
    }

    /// Un texto en una línea que, si no cabe, se corta por delante (`.truncationMode(.head)`, las rutas) o por el centro
    /// (`.middle`): WinUI sólo corta por el final. Entero, en su ayuda. Ocupa el ancho que le den.
    func recortado(_ t: TextBlock, porElCentro: Bool = false) -> Grid {
        let hueco = Grid(), entero = t.text
        hueco.children.append(t)
        ToolTipService.setToolTip(hueco, entero)
        AutomationProperties.setName(t, entero)
        hueco.sizeChanged.addHandler { _, args in
            guard let sitio = args?.newSize.width else { return }
            let cabe = { (texto: String) in
                t.text = texto
                try? t.measure(Size(width: 10000, height: 100))
                return t.desiredSize.width <= sitio
            }
            t.text = porElCentro ? entero.truncatedMiddle(fits: cabe) : entero.truncatedHead(fits: cabe)
        }
        return hueco
    }

    /// `AppPaths` en pequeño y con letra de listado, a la derecha de su sitio.
    func ruta(_ ruta: String, tamano: Double = 10) -> Grid {
        let t = Self.letra(ruta, tamano: tamano, color: apagado)
        t.fontFamily = Self.fuenteMono
        t.horizontalAlignment = .right
        return recortado(t)
    }

    // MARK: - formulario (`ThemedFormStyle`)

    /// Un apartado: su título, la tarjeta con las filas separadas por una raya y el pie. Devuelve la caja de cada fila,
    /// para esconder la que no toque.
    @discardableResult
    func apartado(_ titulo: String?, _ filas: [FrameworkElement], pie: String? = nil, en formulario: StackPanel) -> [Border] {
        apartado(titulo.map { [encabezado($0)] } ?? [], filas, pie: pie, en: formulario)
    }

    /// El título de un apartado: 11 en negrita y en el segundo color.
    func encabezado(_ titulo: String) -> TextBlock {
        let t = Self.letra(titulo, tamano: 11, peso: 700, color: acento2)
        t.characterSpacing = espaciado(11, tema.titleTracking / 2)
        return t
    }

    /// Lo mismo, con botones en la cabecera: el primero, a la izquierda; los demás, a la derecha.
    @discardableResult
    func apartado(_ cabecera: [FrameworkElement], _ filas: [FrameworkElement], pie: String? = nil,
                  en formulario: StackPanel) -> [Border] {
        let caja = StackPanel()
        caja.orientation = .vertical
        caja.spacing = 6
        if let titulo = cabecera.first {
            let arriba = PiezasExplorador.enFila([(.star, [titulo]), (.auto, [enLinea(Array(cabecera.dropFirst()), separacion: 6)])])
            arriba.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0)
            caja.children.append(arriba)
        }
        let lista = StackPanel()
        lista.orientation = .vertical
        let cajas = filas.enumerated().map { i, fila in self.caja(fila, raya: i > 0) }
        for c in cajas { lista.children.append(c) }
        let tarjeta = Border()
        tarjeta.child = lista
        tarjeta.background = panel(alfa: 0.45)
        tarjeta.borderBrush = acento(alfa: tema.style == .neon ? 0.35 : 0.15)
        tarjeta.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        tarjeta.cornerRadius = Self.radio(esquinas(6))
        caja.children.append(tarjeta)
        if let pie, !pie.isEmpty {
            let p = parrafo(pie, tamano: 10.5, apagado: true)
            p.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0)
            caja.children.append(p)
        }
        formulario.children.append(caja)
        return cajas
    }

    /// La caja de una fila de la tarjeta, con la raya que la separa de la de arriba.
    func caja(_ fila: FrameworkElement, raya: Bool = true) -> Border {
        let c = Border()
        c.child = fila
        c.borderBrush = panel
        c.borderThickness = Thickness(left: 0, top: raya ? 1 : 0, right: 0, bottom: 0)
        c.padding = Thickness(left: 12, top: 7, right: 12, bottom: 7)
        return c
    }

    /// Etiqueta a la izquierda y el control a la derecha (`ThemedLabeledStyle`).
    func fila(_ etiqueta: String, _ control: FrameworkElement, id: String? = nil) -> Grid {
        fila(parrafo(etiqueta), control, nombre: etiqueta, id: id)
    }

    /// Lo mismo, con la etiqueta ya hecha (para cambiarle el texto después).
    func fila(_ t: TextBlock, _ control: FrameworkElement, nombre: String, id: String? = nil) -> Grid {
        let g = Grid()
        for tipo in [GridUnitType.star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            g.columnDefinitions.append(c)
        }
        t.verticalAlignment = .center
        t.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
        control.verticalAlignment = .center
        Grid.setColumn(t, Int32(0))
        Grid.setColumn(control, Int32(1))
        g.children.append(t)
        g.children.append(control)
        // (el nombre de un desplegable es el valor que enseña; la etiqueta, su ayuda)
        if control.name != Desplegable.marca { AutomationProperties.setName(control, nombre) }
        if let id { AutomationProperties.setAutomationId(control, id) }
        return g
    }

    /// Un campo que ocupa lo que deje su etiqueta, hasta `ancho`, y pegado a la derecha (`TextField` con `maxWidth: 380`).
    func fila(_ etiqueta: String, campo: FrameworkElement, detras: [FrameworkElement] = [], ancho: Double = 380) -> Grid {
        let t = parrafo(etiqueta), hueco = Border()
        t.verticalAlignment = .center
        t.maxWidth = 280
        t.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
        campo.verticalAlignment = .center
        let g = PiezasExplorador.enFila([(.auto, [t]), (.star, [hueco]), (.star, [campo]), (.auto, detras.isEmpty ? [] : [enLinea(detras)])])
        // (el campo, hasta su máximo; lo que sobre, al hueco)
        g.columnDefinitions[1]?.width = GridLength(value: 0.001, gridUnitType: .star)
        g.columnDefinitions[2]?.maxWidth = ancho
        if let ultimo = detras.first { ultimo.margin = Thickness(left: 8, top: 0, right: 0, bottom: 0) }
        AutomationProperties.setName(campo, etiqueta)
        return g
    }

    func enLinea(_ elementos: [FrameworkElement], separacion: Double = 8) -> StackPanel {
        let s = StackPanel()
        s.orientation = .horizontal
        s.spacing = separacion
        for x in elementos {
            x.verticalAlignment = .center
            s.children.append(x)
        }
        return s
    }

    /// El pie de un diálogo, como en el Mac: a la izquierda lo suyo y «Cancelar»/confirmar a la derecha.
    func pie(_ izquierda: [FrameworkElement], _ derecha: [FrameworkElement]) -> Grid {
        let g = Grid()
        g.columnSpacing = 8
        for tipo in [GridUnitType.star, .auto] {
            let c = ColumnDefinition()
            c.width = GridLength(value: 1, gridUnitType: tipo)
            g.columnDefinitions.append(c)
        }
        let a = enLinea(izquierda)
        let b = enLinea(derecha)
        Grid.setColumn(b, Int32(1))
        g.children.append(a)
        g.children.append(b)
        g.margin = Thickness(left: 0, top: 6, right: 0, bottom: 0)
        return g
    }
}

/// `ThemedSegmented`. Quien lo pone lo guarda (si no va a hacerse de nuevo al elegir): sin nadie que lo guarde, el clic no
/// marca la opción pulsada.
final class Segmentos {
    let vista = StackPanel()
    var valor: String { didSet { if valor != oldValue { pintar() } } }
    private let e: EstiloMac
    private var botones: [(valor: String, boton: Button, letra: TextBlock)] = []

    init(_ e: EstiloMac, _ opciones: FormOptions<String>, _ actual: String, id: String, _ elegir: @escaping (String) -> Void) {
        (self.e, valor) = (e, actual)
        vista.orientation = .horizontal
        vista.spacing = 2
        vista.padding = Thickness(left: 2, top: 2, right: 2, bottom: 2)
        vista.background = e.panel(alfa: 0.6)
        vista.borderBrush = e.acento(alfa: 0.25)
        vista.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        vista.cornerRadius = EstiloMac.radio(e.esquinas(4) + 2)
        vista.horizontalAlignment = .left
        for (suyo, texto) in opciones {
            let b = Button(), letra = EstiloMac.letra(texto, tamano: 11.5, peso: 600)
            b.content = letra
            b.padding = Thickness(left: 10, top: 0, right: 10, bottom: 0)
            b.height = 22
            b.minHeight = 0
            AutomationProperties.setAutomationId(b, "\(id)_\(suyo)")
            AutomationProperties.setName(b, texto)
            b.click.addHandler { [weak self] _, _ in
                self?.valor = suyo
                elegir(suyo)
            }
            botones.append((suyo, b, letra))
            vista.children.append(b)
        }
        pintar()
    }

    private func pintar() {
        for (suyo, b, letra) in botones {
            let on = suyo == valor
            e.plano(b, fijo: on ? e.acento : e.transparente)
            b.cornerRadius = EstiloMac.radio(e.esquinas(4))
            letra.foreground = on ? EstiloMac.pincel(e.tema.accent.readable) : e.texto
            b.name = on ? BrilloControles.segmento : ""
            AutomationProperties.setItemStatus(b, on ? L("elegido") : "")
        }
    }
}
