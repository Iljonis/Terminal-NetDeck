import NetDeckCore
import WinUI

/// `ThemedPicker` del Mac: el valor elegido con sus dos flechas y, al pulsarlo, el menú con las opciones y la marca en la
/// elegida. Un panel guarda el que tiene que leer o cambiar después; `EstiloMac.desplegable` da el botón ya puesto.
/// // no verificado en Windows
final class Desplegable {
    typealias Opciones = FormOptions<String>

    /// Lo que miran los eventos del botón: con el propio `Desplegable` se retendrían el uno al otro.
    private final class Estado {
        var opciones: Opciones = []
        var valor = ""
        var elegir: (String) -> Void = { _ in }
        let letra = EstiloMac.letra("", tamano: 12)

        func pintar() { letra.text = opciones.first { $0.value == valor }?.label ?? "—" }
    }

    /// Con esto en su nombre, `EstiloMac.fila` no le pone el suyo para el lector de pantalla: es el valor que enseña.
    static let marca = "NetDeck.desplegable"

    let boton = Button()
    private let estado = Estado()

    var valor: String {
        get { estado.valor }
        set { estado.valor = newValue; estado.pintar() }
    }
    var opciones: Opciones {
        get { estado.opciones }
        set { estado.opciones = newValue; estado.pintar() }
    }

    /// `nombre`: lo que es, para el lector de pantalla. `ancho`: el mínimo, con el valor a la derecha.
    init(_ e: EstiloMac, _ opciones: Opciones, _ actual: String, nombre: String, id: String? = nil, ancho: Double? = nil,
         _ elegir: @escaping (String) -> Void = { _ in }) {
        (estado.opciones, estado.valor, estado.elegir) = (opciones, actual, elegir)
        estado.pintar()
        e.vestir(boton)
        boton.name = Self.marca
        boton.background = e.panel(alfa: 0.7)
        boton.borderBrush = e.acento(alfa: 0.25)
        boton.padding = Thickness(left: 9, top: 2, right: 9, bottom: 2)
        EstiloMac.conservarColores(boton, encima: e.panel, pulsado: e.panel, borde: e.acento(alfa: 0.8))
        for estado in ["PointerOver", "Pressed"] { _ = boton.resources?.insert("ButtonForeground" + estado, e.texto) }
        let flechas = StackPanel()
        for (glifo, margen) in [(Glifo.flechaArriba, 0.0), (Glifo.flechaAbajo, -1.0)] {
            let flecha = EstiloMac.icono(glifo, tamano: 6.5, color: e.acento)
            flecha.margin = Thickness(left: 0, top: margen, right: 0, bottom: 0)
            flechas.children.append(flecha)
        }
        flechas.verticalAlignment = .center
        boton.content = e.enLinea([estado.letra, flechas], separacion: 6)
        boton.horizontalContentAlignment = ancho == nil ? .center : .right
        if let ancho { boton.minWidth = ancho }
        AutomationProperties.setLabeledBy(boton, estado.letra)
        AutomationProperties.setHelpText(boton, nombre)
        if let id { AutomationProperties.setAutomationId(boton, id) }
        boton.flyout = MenuTema.alAbrir(hacia: .bottom) { [estado] in
            estado.opciones.map { o in
                .opcion(o.label, elegida: o.value == estado.valor) {
                    guard o.value != estado.valor else { return }
                    estado.valor = o.value
                    estado.pintar()
                    estado.elegir(o.value)
                }
            }
        }
    }
}

extension Desplegable {
    /// Las de valores que no son texto: cada uno, por cómo se escribe.
    static func conClave<V>(_ opciones: FormOptions<V>) -> Opciones { opciones.map { ("\($0.value)", $0.label) } }
}

extension EstiloMac {
    func desplegable(_ opciones: Desplegable.Opciones, _ actual: String, nombre: String, id: String? = nil,
                     ancho: Double? = nil, _ elegir: @escaping (String) -> Void) -> Button {
        Desplegable(self, opciones, actual, nombre: nombre, id: id, ancho: ancho, elegir).boton
    }
}
