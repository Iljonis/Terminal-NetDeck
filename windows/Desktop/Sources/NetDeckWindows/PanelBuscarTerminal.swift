import NetDeckCore
import WinUI

/// Buscar en lo que hay en el terminal, con las piezas de los diálogos del Mac. // no verificado en Windows
final class PanelBuscarTerminal {
    let view = ScrollViewer()
    var onSearch: ((String) -> Void)?
    var onClose: (() -> Void)?

    private var consulta = TextBox()
    private var resultado = TextBox()
    private var estado = TextBlock()
    private var enfocarTrasDiseño = false

    init() {
        view.layoutUpdated.addHandler { [weak self] _, _ in
            guard let self, self.enfocarTrasDiseño, self.view.visibility == .visible,
                  self.consulta.actualWidth > 0 else { return }
            self.enfocarTrasDiseño = false
            _ = try? self.consulta.focus(.programmatic)
        }
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
        view.visibility = .collapsed
    }

    /// Al abrirlo: con el tema de ahora, vacío de resultados y con la última búsqueda escrita.
    func reset(title: String) {
        enfocarTrasDiseño = true
        let e = EstiloMac.actual
        let anterior = consulta.text
        consulta = TextBox()
        resultado = TextBox()
        estado = e.parrafo("", tamano: 11, apagado: true)

        consulta.text = anterior
        consulta.placeholderText = L("Texto que buscar")
        consulta.width = 420
        AutomationProperties.setAutomationId(consulta, "BuscarTerminal_Consulta")
        AutomationProperties.setName(consulta, L("Texto que buscar"))
        consulta.keyDown.addHandler { [weak self] _, args in
            guard let self, let args, args.key.rawValue == 13 else { return }
            args.handled = true
            self.onSearch?(self.consulta.text)
        }
        resultado.isReadOnly = true
        resultado.acceptsReturn = true
        resultado.fontFamily = EstiloMac.fuenteMono
        resultado.fontSize = 12.5
        resultado.minHeight = 180
        resultado.maxHeight = 420
        AutomationProperties.setAutomationId(resultado, "BuscarTerminal_Resultados")
        let buscar = e.boton(L("Buscar"), id: "BuscarTerminal_Buscar", glifo: Glifo.buscar, papel: .principal) { [weak self] in
            guard let self else { return }
            self.onSearch?(self.consulta.text)
        }
        let cerrar = e.boton(L("Cerrar"), id: "BuscarTerminal_Cerrar", glifo: Glifo.cerrar) { [weak self] in
            self?.onClose?()
        }

        let form = StackPanel()
        form.spacing = 10
        form.width = 640
        form.margin = Thickness(left: 14, top: 8, right: 14, bottom: 12)
        form.children.append(e.cabecera(L("Buscar en «\(title)»"), tamano: 15))
        form.children.append(e.enLinea([consulta, buscar]))
        form.children.append(resultado)
        form.children.append(e.pie([estado], [cerrar]))
        view.content = form
    }

    func show(lines: [String], total: Int) {
        estado.text = total == 0 ? L("Sin coincidencias") : L("Mostrando \(lines.count) de \(total) coincidencias")
        resultado.text = lines.joined(separator: "\n")
    }
}
