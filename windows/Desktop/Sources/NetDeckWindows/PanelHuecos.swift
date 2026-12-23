import NetDeckCore
import WinUI

/// Rellenar los huecos de un botón ({{interfaz}}, {{peer=192.0.2.1}}), la hoja `ButtonFillSheet` del Mac (520 de ancho): la
/// orden tal como quedará, un campo por hueco con lo que propone `ButtonHoles` y «Cancelar» / «Enviar».
/// // no verificado en Windows
final class PanelHuecos {
    let view = ScrollViewer()
    var onEnviar: ((CommandButton, [String: String]) -> Void)?
    var onCancelar: (() -> Void)?

    // (se hacen de nuevo cada vez que se abre, con el tema de entonces)
    private var vista = TextBlock()
    private var boton: CommandButton?
    private var valores: [String: String] = [:]

    init() {
        view.verticalScrollBarVisibility = .auto
        view.horizontalScrollBarVisibility = .disabled
    }

    /// `sugerencias`: lo que se propone para un hueco (por su nombre).
    func show(_ boton: CommandButton, multiExec: Bool, sugerencias: (String) -> [String]) {
        let e = EstiloMac.actual
        let propuestas = Dictionary(boton.holes.map { ($0.name, sugerencias($0.name)) }, uniquingKeysWith: { a, _ in a })
        self.boton = boton
        valores = ButtonHoles.initialValues(boton.holes) { propuestas[$0] ?? [] }
        vista = e.parrafo("", tamano: 12)
        vista.fontFamily = EstiloMac.fuenteMono
        vista.foreground = e.acento2
        vista.isTextSelectionEnabled = true

        let form = StackPanel()
        form.spacing = 14
        form.padding = Thickness(left: 20, top: 20, right: 20, bottom: 20)
        form.children.append(EstiloMac.letra(boton.name, tamano: 15, peso: 700, color: e.texto))
        form.children.append(vista)
        for hueco in boton.holes {
            let campo = e.campo(valores[hueco.name] ?? "", indicacion: hueco.value, id: "Huecos_" + hueco.name) { [weak self] texto in
                self?.valores[hueco.name] = texto
                self?.pintarVista()
            }
            form.children.append(fila(e, hueco.name, campo, propuestas[hueco.name] ?? []))
        }
        let cancelar = e.boton(L("Cancelar"), id: "Huecos_Cancelar") { [weak self] in self?.onCancelar?() }
        let enviar = e.boton(multiExec ? L("Enviar a todas (MultiExec)") : L("Enviar"), id: "Huecos_Enviar") { [weak self] in self?.mandar() }
        form.children.append(e.pie([], [cancelar, enviar]))
        view.content = form
        pintarVista()
    }

    private func fila(_ e: EstiloMac, _ nombre: String, _ campo: TextBox, _ propuestas: [String]) -> Grid {
        let etiqueta = EstiloMac.letra(nombre, tamano: 13, color: e.texto), lista = Button()
        etiqueta.width = 110
        etiqueta.textAlignment = .right
        etiqueta.textTrimming = .characterEllipsis
        etiqueta.verticalAlignment = .center
        AutomationProperties.setName(campo, nombre)
        campo.keyDown.addHandler { [weak self] _, args in
            guard let args, args.key.rawValue == 13 else { return }
            args.handled = true
            self?.mandar()
        }
        e.vestir(lista)
        lista.content = EstiloMac.icono(Glifo.lista, tamano: 12)
        lista.isEnabled = !propuestas.isEmpty
        lista.flyout = MenuTema.alAbrir { [weak campo] in propuestas.map { p in .orden(p) { campo?.text = p } } }
        ToolTipService.setToolTip(lista, L("Sugerencias"))
        AutomationProperties.setName(lista, L("Sugerencias"))
        let g = PiezasExplorador.enFila([(.auto, [etiqueta]), (.star, [campo]), (.auto, [lista])])
        g.columnSpacing = 8
        return g
    }

    private func pintarVista() {
        if let boton { vista.text = boton.filled(ButtonHoles.finalValues(boton.holes, valores)) }
    }

    private func mandar() {
        guard let boton else { return }
        let finales = ButtonHoles.finalValues(boton.holes, valores)
        for hueco in boton.holes { ButtonHoles.remember(hueco.name, finales[hueco.name] ?? "") }
        onEnviar?(boton, finales)
    }
}
