import NetDeckCore
import struct UWP.FontWeight
import WinUI

/// El aspecto de un botón de icono, el mismo de `IconButton` e `IconMenu` del Mac: 30×26, el icono a 13 y, si lo lleva,
/// su número al lado; el panel al 40 % (al 90 % con el ratón encima, y el icono en su color) y, encendido, relleno
/// entero de su color. Lo pinta una caja dentro del botón, no su plantilla: ésta lee los colores una sola vez, y al
/// encenderse seguían los de antes. // no verificado en Windows
final class IconoBarra {
    /// Los iconos de la barra que Segoe no tiene parecidos, hechos con formas.
    enum Figura {
        /// Un punto en su aro (`record.circle`), una ■ en un círculo (`stop.circle.fill`) y tres columnas
        /// (`rectangle.split.3x1.fill`).
        case grabar, parar, columnas
    }

    private final class Aspecto {
        let estilo: EstiloMac
        let tinte: SolidColorBrush?
        let numero = EstiloMac.letra("", tamano: 11, peso: 700)
        var pintarIcono: (SolidColorBrush, SolidColorBrush) -> Void = { _, _ in }
        var activo = false
        var encima = false

        init(_ estilo: EstiloMac, _ tinte: SolidColorBrush?) {
            self.estilo = estilo
            self.tinte = tinte
        }

        func pintar(_ caja: Border) {
            let color = tinte ?? estilo.acento
            let fondo = activo ? color : estilo.panel(alfa: encima ? 0.9 : 0.4)
            let letra = activo ? EstiloMac.pincel(estilo.tema.background.opaque) : encima ? color : tinte ?? estilo.texto
            caja.background = fondo
            pintarIcono(letra, activo ? color : EstiloMac.pincel(estilo.tema.bar.opaque))
            numero.foreground = letra
        }
    }

    private let caja = Border()
    private let glifo: TextBlock?
    private let aspecto: Aspecto

    fileprivate init(_ estilo: EstiloMac, _ boton: Button, _ simbolo: String, _ figura: Figura?, _ tinte: SolidColorBrush?) {
        let aspecto = Aspecto(estilo, tinte)
        self.aspecto = aspecto
        let icono: FrameworkElement
        if let figura {
            glifo = nil
            let (dibujo, pintar) = Self.dibujar(figura)
            icono = dibujo
            aspecto.pintarIcono = pintar
        } else {
            let texto = EstiloMac.icono(simbolo, tamano: 13)
            glifo = texto
            icono = texto
            aspecto.pintarIcono = { color, _ in texto.foreground = color }
        }
        aspecto.numero.visibility = .collapsed
        let piezas = StackPanel()
        piezas.orientation = .horizontal
        piezas.spacing = 3
        piezas.horizontalAlignment = .center
        piezas.verticalAlignment = .center
        piezas.children.append(icono)
        piezas.children.append(aspecto.numero)
        caja.child = piezas
        caja.padding = Thickness(left: 7, top: 0, right: 7, bottom: 0)
        caja.cornerRadius = EstiloMac.radio(estilo.tema.cornerRadius ?? 6)
        // (en la caja y con `sender`: así ni el botón ni ella se retienen a sí mismos, y al vestirlo otra vez no se suman)
        caja.pointerEntered.addHandler { sender, _ in
            aspecto.encima = true
            (sender as? Border).map(aspecto.pintar)
        }
        caja.pointerExited.addHandler { sender, _ in
            aspecto.encima = false
            (sender as? Border).map(aspecto.pintar)
        }
        aspecto.pintar(caja)

        boton.content = caja
        boton.minWidth = 30
        boton.minHeight = 0
        boton.height = 26
        boton.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
        boton.borderThickness = boton.padding
        boton.horizontalContentAlignment = .stretch
        boton.verticalContentAlignment = .stretch
        boton.cornerRadius = caja.cornerRadius
        boton.verticalAlignment = .center
        boton.background = estilo.transparente
        EstiloMac.conservarColores(boton, encima: estilo.transparente, pulsado: estilo.acento(alfa: 0.3))
        _ = boton.resources?.insert("ButtonBackgroundDisabled", estilo.transparente)
    }

    /// Encendido o no, su número (nil: ninguno) y, en los temas que brillan, su halo (0,6 y radio 6, como el Mac).
    func marcar(activo: Bool, numero: Int? = nil, halo: Halo? = nil) {
        aspecto.activo = activo
        aspecto.numero.text = numero.map(String.init) ?? ""
        aspecto.numero.visibility = numero == nil ? .collapsed : .visible
        aspecto.pintar(caja)
        if let halo {
            let e = aspecto.estilo
            e.halo(para: halo, color: (aspecto.tinte ?? e.acento).color, opacidad: 0.6, radio: 6,
                   esquinas: e.tema.cornerRadius ?? 6, encendido: activo)
        }
    }

    func cambiar(glifo nuevo: String) { glifo?.text = nuevo }

    /// La figura, de 13×13, y cómo pintarla: con su color y el de lo que hay detrás (el hueco de la ■).
    private static func dibujar(_ figura: Figura) -> (FrameworkElement, (SolidColorBrush, SolidColorBrush) -> Void) {
        let lienzo = Grid()
        lienzo.width = 13
        lienzo.height = 13
        lienzo.verticalAlignment = .center
        func circulo(_ lado: Double, trazo: Double = 0) -> Ellipse {
            let c = Ellipse()
            c.width = lado
            c.height = lado
            c.strokeThickness = trazo
            lienzo.children.append(c)
            return c
        }
        switch figura {
        case .grabar:
            let aro = circulo(13, trazo: 1.5), punto = circulo(5.5)
            return (lienzo, { color, _ in aro.stroke = color; punto.fill = color })
        case .parar:
            let disco = circulo(14), hueco = Border()
            hueco.width = 5
            hueco.height = 5
            hueco.cornerRadius = EstiloMac.radio(1)
            lienzo.children.append(hueco)
            return (lienzo, { color, fondo in disco.fill = color; hueco.background = fondo })
        case .columnas:
            lienzo.width = 14
            let columnas = [HorizontalAlignment.left, .center, .right].map { lado in
                let c = Border()
                c.width = 3.8
                c.height = 11
                c.cornerRadius = EstiloMac.radio(1)
                c.horizontalAlignment = lado
                lienzo.children.append(c)
                return c
            }
            return (lienzo, { color, _ in columnas.forEach { $0.background = color } })
        }
    }
}

extension EstiloMac {
    /// Viste `boton` de botón de icono, con su ayuda; su nombre (para el lector de pantalla) es `nombre` o, si no, la
    /// ayuda hasta los «:» o el atajo, como en el Mac.
    @discardableResult
    func vestirIcono(_ boton: Button, _ glifo: String, figura: IconoBarra.Figura? = nil, ayuda: String, id: String,
                     tinte: SolidColorBrush? = nil, nombre: String? = nil) -> IconoBarra {
        ToolTipService.setToolTip(boton, ayuda)
        AutomationProperties.setName(boton, nombre ?? AccessibilityText.label(fromHelp: ayuda))
        AutomationProperties.setHelpText(boton, ayuda)
        AutomationProperties.setAutomationId(boton, id)
        return IconoBarra(self, boton, glifo, figura, tinte)
    }

    func botonIcono(_ glifo: String, figura: IconoBarra.Figura? = nil, ayuda: String, id: String,
                    tinte: SolidColorBrush? = nil, accion: @escaping () -> Void) -> Button {
        let b = Button()
        vestirIcono(b, glifo, figura: figura, ayuda: ayuda, id: id, tinte: tinte)
        b.click.addHandler { _, _ in accion() }
        return b
    }
}
