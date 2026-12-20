import Foundation
import NetDeckCore
import struct UWP.FontWeight
import WinUI

/// Las piezas de los paneles y diálogos con el aspecto del Mac (G1 de PENDIENTE): el botón con borde de acento
/// (`ThemedButtonStyle`), el principal relleno y el destructivo (`NeonButton`), las tarjetas con filas
/// (`ThemedFormStyle`), etiqueta a la izquierda y control a la derecha, el título del panel y los segmentos. Los colores
/// de los campos y desplegables ya los pone `vestirControles` en el marco. // no verificado en Windows
extension EstiloMac {
    enum Papel { case normal, principal, destructivo }

    // MARK: - botones

    func vestir(_ b: Button) {
        b.background = panel(alfa: 0.6)
        b.borderBrush = acento(alfa: 0.6)
        b.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        b.cornerRadius = Self.radio(5)
        b.minHeight = 24
        b.padding = Thickness(left: 10, top: 2, right: 10, bottom: 2)
    }

    /// Texto (y glifo) de un botón. Sin color propio: lo hereda del botón, así se apaga solo al desactivarlo.
    static func contenido(_ titulo: String, glifo: String? = nil, peso: UInt16 = 500) -> StackPanel {
        let fila = StackPanel()
        fila.orientation = .horizontal
        fila.spacing = 6
        fila.horizontalAlignment = .center
        if let glifo { fila.children.append(icono(glifo, tamano: 11)) }
        let t = letra(titulo, tamano: 12, peso: peso)
        fila.children.append(t)
        return fila
    }

    /// Pone `titulo` (y `glifo`) a un botón ya creado con el aspecto de su `papel`.
    func rotular(_ b: Button, _ titulo: String, glifo: String? = nil, papel: Papel = .normal) {
        vestir(b)
        b.content = Self.contenido(titulo, glifo: glifo, peso: papel == .normal ? 500 : 600)
        b.name = papel == .principal ? BrilloControles.principal : ""
        AutomationProperties.setName(b, titulo)
        // (se puede llamar otra vez sobre el mismo botón para cambiarle el papel: se fija todo en cada caso)
        let color = papel == .destructivo ? tema.bad : tema.accent
        let encima: SolidColorBrush
        if papel == .normal {
            encima = texto
            Self.conservarColores(b, encima: panel(alfa: 0.9), pulsado: acento(alfa: 0.3), borde: acento)
        } else {
            let relleno = papel == .principal ? acento : mal
            encima = Self.pincel(color.readable)
            b.background = relleno
            b.borderBrush = relleno
            Self.conservarColores(b, encima: Self.pincel(color, alfa: 0.85), pulsado: Self.pincel(color, alfa: 0.7),
                                  borde: relleno)
        }
        b.foreground = encima
        // (sin esto, con el ratón encima la plantilla pone el color de texto normal sobre el relleno)
        _ = b.resources?.insert("ButtonForegroundPointerOver", encima)
        _ = b.resources?.insert("ButtonForegroundPressed", encima)
    }

    func boton(_ titulo: String, id: String, glifo: String? = nil, papel: Papel = .normal,
               _ accion: @escaping () -> Void) -> Button {
        let b = Button()
        rotular(b, titulo, glifo: glifo, papel: papel)
        AutomationProperties.setAutomationId(b, id)
        b.click.addHandler { _, _ in accion() }
        return b
    }

    /// Botones de una sola elección, juntos (`ThemedSegmented`).
    func segmentos(_ opciones: [(valor: String, texto: String)], _ actual: String, id: String,
                   _ elegir: @escaping (String) -> Void) -> StackPanel {
        let s = StackPanel()
        s.orientation = .horizontal
        s.spacing = 2
        for o in opciones {
            let b = Button()
            let on = o.valor == actual
            b.content = Self.letra(o.texto, tamano: 12, peso: on ? 600 : 400, color: on ? sobrePestana : texto)
            b.background = on ? pestana : panel(alfa: 0.6)
            if on { b.name = BrilloControles.segmento }
            b.borderThickness = Thickness(left: 0, top: 0, right: 0, bottom: 0)
            b.cornerRadius = Self.radio(5)
            b.padding = Thickness(left: 12, top: 4, right: 12, bottom: 4)
            Self.conservarColores(b, encima: on ? pestana : panel(alfa: 0.85), pulsado: acento(alfa: 0.3))
            AutomationProperties.setAutomationId(b, "\(id)_\(o.valor)")
            AutomationProperties.setName(b, o.texto)
            b.click.addHandler { _, _ in elegir(o.valor) }
            s.children.append(b)
        }
        return s
    }

    // MARK: - textos

    /// El título de un panel («TÚNELES», «MACROS»): grueso y de acento, como en el Mac.
    func cabecera(_ titulo: String, tamano: Double = 17) -> TextBlock {
        let t = Self.letra(titulo, tamano: tamano, peso: 700, color: acento)
        t.margin = Thickness(left: 0, top: 0, right: 30, bottom: 0)          // (sitio para la ✕ de la tarjeta)
        return t
    }

    func parrafo(_ s: String, tamano: Double = 12, apagado: Bool = false) -> TextBlock {
        let t = TextBlock()
        t.text = s
        t.fontSize = tamano
        t.fontFamily = Self.fuenteInterfaz
        t.textWrapping = .wrap
        t.foreground = apagado ? self.apagado : texto
        return t
    }

    // MARK: - formulario (ThemedFormStyle del Mac)

    /// Un apartado: su título (11 negrita, acento2), la tarjeta con las filas separadas por una raya y el pie (10,5,
    /// apagado). Devuelve la caja de cada fila, para esconder la que no toque.
    @discardableResult
    func apartado(_ titulo: String?, _ filas: [FrameworkElement], pie: String? = nil, en formulario: StackPanel) -> [Border] {
        let caja = StackPanel()
        caja.orientation = .vertical
        caja.spacing = 6
        if let titulo, !titulo.isEmpty {
            let t = Self.letra(titulo, tamano: 11, peso: 700, color: acento2)
            t.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0)
            caja.children.append(t)
        }
        let lista = StackPanel()
        lista.orientation = .vertical
        var cajas: [Border] = []
        for (i, fila) in filas.enumerated() {
            let c = Border()
            c.child = fila
            c.borderBrush = panel
            c.borderThickness = Thickness(left: 0, top: i == 0 ? 0 : 1, right: 0, bottom: 0)
            c.padding = Thickness(left: 12, top: 7, right: 12, bottom: 7)
            lista.children.append(c)
            cajas.append(c)
        }
        let tarjeta = Border()
        tarjeta.child = lista
        tarjeta.background = panel(alfa: 0.45)
        tarjeta.borderBrush = acento(alfa: tema.style == .neon ? 0.35 : 0.15)
        tarjeta.borderThickness = Thickness(left: 1, top: 1, right: 1, bottom: 1)
        tarjeta.cornerRadius = Self.radio(6)
        caja.children.append(tarjeta)
        if let pie, !pie.isEmpty {
            let p = parrafo(pie, tamano: 10.5, apagado: true)
            p.margin = Thickness(left: 4, top: 0, right: 0, bottom: 0)
            caja.children.append(p)
        }
        formulario.children.append(caja)
        return cajas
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
        AutomationProperties.setName(control, nombre)
        if let id { AutomationProperties.setAutomationId(control, id) }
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
