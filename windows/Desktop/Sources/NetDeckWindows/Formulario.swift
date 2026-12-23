import NetDeckCore
import WinUI

/// El `Binding` de SwiftUI: de dónde sale lo que enseña un control y qué hacer al cambiarlo.
struct Enlace<Valor> {
    let leer: () -> Valor
    let escribir: (Valor) -> Void
}

/// Un formulario hecho a mano con las piezas de `EstiloMac`: cada control enseña su `Enlace` y `pintar` pone al día los que
/// dependen de otra cosa, sin tocar el que se está usando. Para montarlo de nuevo se hace otro: lo que avisen tarde los
/// controles del anterior (`TextChanged` llega después) ya no cuenta. // no verificado en Windows
@MainActor
final class Formulario {
    let e = EstiloMac.actual
    let vista = StackPanel()
    private var pintores: [() -> Void] = []

    init(margen: Double = 18) {
        vista.spacing = margen
        vista.padding = Thickness(left: margen, top: margen, right: margen, bottom: margen)
    }

    func pintar() { for pintor in pintores { pintor() } }

    /// Lo que hay que poner al día cuando cambia algo; en el orden en que se apuntan.
    func alPintar(_ pintor: @escaping () -> Void) { pintores.append(pintor) }

    // MARK: - controles

    func campo(_ valor: Enlace<String>, _ indicacion: String = "", id: String) -> TextBox {
        caja(valor) { e.campo($0, indicacion: indicacion, id: id, $1) }
    }

    func editor(_ valor: Enlace<String>, id: String, alto: Double) -> TextBox {
        caja(valor) { e.editor($0, id: id, alto: alto, $1) }
    }

    func secreto(_ titulo: String = "", id: String, _ valor: Enlace<String>) -> PasswordBox {
        e.secreto(titulo, valor.leer(), id: id) { [weak self] texto in
            if self != nil, texto != valor.leer() { valor.escribir(texto) }
        }
    }

    /// `TextChanged` llega también por el texto que se pone aquí: sólo se guarda lo que es distinto, y al repintar no se toca
    /// lo que se está escribiendo.
    private func caja(_ valor: Enlace<String>, _ hacer: (String, @escaping (String) -> Void) -> TextBox) -> TextBox {
        var visto = valor.leer()
        let caja = hacer(visto) { [weak self] texto in
            guard self != nil, texto != valor.leer() else { return }
            valor.escribir(texto)
            visto = valor.leer()
        }
        alPintar {
            guard valor.leer() != visto else { return }
            visto = valor.leer()
            caja.text = visto
        }
        return caja
    }

    /// Con las opciones que toquen en cada momento.
    func desplegable<V: Equatable>(_ nombre: String, id: String, _ opciones: @escaping () -> FormOptions<V>,
                                   _ valor: Enlace<V>) -> Button {
        var ahora = opciones()
        let d = Desplegable(e, Desplegable.conClave(ahora), "\(valor.leer())", nombre: nombre, id: id) { [weak self] elegida in
            guard let self, let opcion = ahora.first(where: { "\($0.value)" == elegida }) else { return }
            valor.escribir(opcion.value)
            pintar()                                    // (si no se ha aceptado, vuelve a lo que había)
        }
        alPintar {
            ahora = opciones()
            d.opciones = Desplegable.conClave(ahora)
            d.valor = "\(valor.leer())"
        }
        return d.boton
    }

    func segmentos<V: Equatable>(_ opciones: FormOptions<V>, id: String, _ valor: Enlace<V>) -> StackPanel {
        let juntos = Segmentos(e, Desplegable.conClave(opciones), "\(valor.leer())", id: id) { elegida in
            if let opcion = opciones.first(where: { "\($0.value)" == elegida }) { valor.escribir(opcion.value) }
        }
        alPintar { juntos.valor = "\(valor.leer())" }
        return juntos.vista
    }

    func interruptor(_ valor: Enlace<Bool>) -> ToggleSwitch {
        let s = e.interruptor(valor.leer()) { if $0 != valor.leer() { valor.escribir($0) } }
        s.margin = EstiloMac.margenInterruptor
        alPintar { if s.isOn != valor.leer() { s.isOn = valor.leer() } }
        return s
    }

    /// `Slider`, entre su nombre y su valor.
    func deslizador(_ nombre: String, _ rango: ClosedRange<Double>, paso: Double, id: String, _ valor: Enlace<Double>,
                    _ escrito: @escaping (Double) -> String) -> (fila: Grid, control: Slider) {
        let s = Slider(), cifra = e.parrafo(escrito(valor.leer()))
        s.minimum = rango.lowerBound
        s.maximum = rango.upperBound
        s.stepFrequency = paso
        s.value = valor.leer()
        AutomationProperties.setAutomationId(s, id)
        AutomationProperties.setName(s, nombre)
        cifra.width = 50
        cifra.textAlignment = .right
        s.valueChanged.addHandler { _, args in
            if let nuevo = args?.newValue, nuevo != valor.leer() { valor.escribir(nuevo) }
        }
        alPintar {
            if s.value != valor.leer() { s.value = valor.leer() }
            cifra.text = escrito(valor.leer())
        }
        return (enFila([(.auto, e.parrafo(nombre)), (.star, s), (.auto, cifra)]), s)
    }

    // MARK: - textos y apartados

    private func enFila(_ partes: [(GridUnitType, FrameworkElement)]) -> Grid {
        let g = PiezasExplorador.enFila(partes.map { ($0.0, [$0.1]) })
        g.columnSpacing = 10
        for (_, parte) in partes { parte.verticalAlignment = .center }
        return g
    }

    /// Una ruta, cortada por delante si no cabe, con lo suyo detrás.
    func ruta(_ etiqueta: String? = nil, tamano: Double = 12, con botones: [FrameworkElement], _ texto: @escaping () -> String) -> Grid {
        let hueco = Border()
        var puesta: String?
        alPintar { [e] in
            let ahora = texto()
            guard ahora != puesta else { return }
            puesta = ahora
            let t = EstiloMac.letra(ahora, tamano: tamano, color: e.texto)
            t.fontFamily = EstiloMac.fuenteMono
            hueco.child = e.recortado(t)
        }
        return enFila((etiqueta.map { [(.auto, e.parrafo($0))] } ?? []) + [(.star, hueco), (.auto, e.enLinea(botones))])
    }

    /// Filas que salen de unos datos: se hacen de nuevo sólo si los datos cambian. Va la última de su apartado.
    func lista<Datos: Equatable>(_ datos: @escaping () -> Datos, _ filas: @escaping (Datos) -> [FrameworkElement]) -> StackPanel {
        let pila = StackPanel()
        var puestos: Datos?
        alPintar { [e] in
            let ahora = datos()
            guard ahora != puestos else { return }
            puestos = ahora
            pila.children.clear()
            for (i, fila) in filas(ahora).enumerated() { pila.children.append(e.caja(fila, raya: i > 0)) }
            pila.visibility = pila.children.isEmpty ? .collapsed : .visible
        }
        return pila
    }

    /// Cada fila de la lista lleva su caja, como las de arriba.
    func apartado(_ titulo: String, _ filas: [FrameworkElement] = [], lista: StackPanel, pie: String? = nil) {
        apartado([e.encabezado(titulo)], filas + [lista], pie: pie).last?.padding = Thickness(left: 0, top: 0, right: 0, bottom: 0)
    }

    func nota(_ texto: String) -> TextBlock { e.parrafo(texto, tamano: 10.5, apagado: true) }

    /// Un aviso que depende de lo demás; sin texto se va, con su hueco.
    func nota(_ color: SolidColorBrush? = nil, _ texto: @escaping () -> String?) -> TextBlock {
        let t = nota("")
        if let color { t.foreground = color }
        alPintar {
            let dicho = texto()
            EstiloMac.poner(dicho ?? "", en: t)
            t.visibility = dicho == nil ? .collapsed : .visible
        }
        return t
    }

    /// Una nota con sus botones a la derecha.
    func nota(_ texto: TextBlock, con botones: FrameworkElement) -> Grid {
        texto.verticalAlignment = .center
        texto.margin = Thickness(left: 0, top: 0, right: 10, bottom: 0)
        return PiezasExplorador.enFila([(.star, [texto]), (.auto, [botones])])
    }

    func apartado(_ titulo: String?, _ filas: [FrameworkElement], pie: String? = nil) {
        apartado(titulo.map { [e.encabezado($0)] } ?? [], filas, pie: pie)
    }

    /// La caja de cada fila se esconde con ella.
    @discardableResult
    func apartado(_ cabecera: [FrameworkElement], _ filas: [FrameworkElement], pie: String? = nil) -> [Border] {
        let cajas = e.apartado(cabecera, filas, pie: pie, en: vista)
        alPintar { for (fila, caja) in zip(filas, cajas) { caja.visibility = fila.visibility } }
        return cajas
    }
}
